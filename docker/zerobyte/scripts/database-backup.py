import contextlib, ctypes, datetime, fcntl, gzip, hashlib, json, os, shutil, signal, stat
import socket, sqlite3, subprocess, sys, tempfile, time
from pathlib import Path

# Values are supplied by the root-owned systemd environment file.
MEDIA = None
DATA = None
DEST = None
EMPTY_PLACEHOLDERS = {"aurral/config/server-owner.sqlite"}
FORMAT = "picaro-zerobyte-db-v1"
# Exact persistent SQLite databases from G3's inventory.
REQUIRED = """
beszel/data/data.db
beszel/data/auxiliary.db
arcane/data/arcane.francis.db
arcane/data/arcane.db
prowlarr/config/prowlarr.db
lidarr/library/lidarr.db
seerr/config/db/db.sqlite3
slskd/data/transfers.db
slskd/data/messaging.db
zerobyte/data/zerobyte.db
aurral/config/server-owner.sqlite
aurral/config/aurral.db
sonarr/config/sonarr.db
radarr/library/radarr.db
jellyfin/library/data/data/jellyfin.db
jellyfin/library/data/data/playback_reporting.db
romm-sync-bridge/romm_sync.db
""".split()
OPTIONAL = """
slskd/data/events.db
slskd/data/search.db
code-server/config/data/User/globalStorage/agent-host.db
webtop/config/.local/share/pki/nssdb/key4.db
webtop/config/.local/share/pki/nssdb/cert9.db
""".split()
SKIPPED = [
    "GG Requestz Redis (configured as non-persistent cache)",
    "Syncthing index-v2 (rebuildable index)",
    "*arr logs.db, Zerobyte cache.db, slskd shares.local.bak.db",
    "Webtop browser/cache databases except NSS key/cert databases",
    "AdGuard statistics and sessions (separate non-core state)",
    "Raw PostgreSQL/MariaDB data directories; use logical dumps instead",
    "Non-inventoried or extensionless DBs; app configs are a separate backup",
]

def run(args, log, out=subprocess.PIPE, inp=subprocess.DEVNULL):
    with log.open("ab") as err:
        result = subprocess.run(args, stdin=inp, stdout=out, stderr=err,
                                timeout=600, check=True)
    return result.stdout

def postgres(container, name, target, log):
    with target.open("xb") as out:
        run(["docker","exec",container,"sh","-ec", '''
            test "$POSTGRES_DB" = "$1"
            test "$POSTGRES_USER" = "$1"
            export PGPASSWORD="${POSTGRES_PASSWORD:?}"
            exec pg_dump --no-password -h 127.0.0.1 -U "$POSTGRES_USER" \
              -d "$POSTGRES_DB" -Fc --lock-wait-timeout=10s
        ''',"sh",name],log,out)
    for options in (["--list"], ["--file=/dev/null"]):
        with target.open("rb") as inp:
            run(["docker","exec","-i",container,"pg_restore",*options],
                log,subprocess.DEVNULL,inp)

def mariadb(target, log):
    base = ["docker","exec","romm-db","sh","-ec"]
    auth = 'test "$MARIADB_DATABASE" = romm; export MYSQL_PWD="${MARIADB_ROOT_PASSWORD:?}"; '
    query = """SELECT COUNT(*), COALESCE(SUM(ENGINE IS NULL OR ENGINE <> 'InnoDB'),0)
               FROM information_schema.TABLES
               WHERE TABLE_SCHEMA='romm' AND TABLE_TYPE='BASE TABLE'"""
    result = run(base+[auth+'exec mariadb -u root --batch --skip-column-names -e "$1"',
                       "sh",query],log).split()
    if len(result) != 2 or int(result[0]) == 0 or int(result[1]) != 0:
        raise RuntimeError("RomM has no base tables or has non-InnoDB tables")
    raw = target.with_suffix("")  # private intermediate .sql
    with raw.open("xb") as out:
        run(base+[auth+'''exec mariadb-dump -u root --single-transaction
            --quick --skip-lock-tables --routines --events --triggers
            --hex-blob --comments --dump-date "$MARIADB_DATABASE"'''.replace("\n"," ")],log,out)
    with raw.open("rb") as f:
        f.seek(max(0,raw.stat().st_size-4096))
        if b"-- Dump completed on " not in f.read():
            raise RuntimeError("MariaDB completion marker missing")
    with raw.open("rb") as inp, gzip.open(target,"xb",compresslevel=6) as out:
        shutil.copyfileobj(inp,out)
    with gzip.open(target,"rb") as inp:
        if hashlib.file_digest(inp,"sha256").hexdigest() != digest(raw):
            raise RuntimeError("MariaDB gzip verification failed")
    raw.unlink()

def empty_placeholder(source):
    """Only the observed Aurral placeholder can be skipped, and never with live sidecars."""
    return (source.is_file() and not source.is_symlink()
            and source.resolve() == source and source.stat().st_size == 0
            and not any(p.exists() or p.is_symlink()
                        for p in (Path(str(source) + suffix)
                                  for suffix in ("-wal", "-shm", "-journal"))))


def sqlite_backup(source, target):
    if not source.is_file() or source.resolve() != source:
        raise RuntimeError("Missing database or unexpected symlink")
    with source.open("rb") as f:
        if f.read(16) != b"SQLite format 3\x00":
            raise RuntimeError("Not a recognized SQLite database")
    target.parent.mkdir(parents=True,exist_ok=True)
    deadline = time.monotonic()+180
    def progress(*args):
        if time.monotonic() > deadline:
            raise TimeoutError("SQLite backup timed out")
        return 0
    with contextlib.closing(sqlite3.connect(source.as_uri()+"?mode=ro",
                                          uri=True,timeout=5)) as src:
        with contextlib.closing(sqlite3.connect(target,timeout=5)) as dst:
            src.backup(dst,pages=256,progress=progress,sleep=0.25)
            dst.execute("PRAGMA journal_mode=DELETE")
            dst.set_progress_handler(progress,10000)
            if dst.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
                raise RuntimeError("SQLite integrity check failed")
    # Verify no separate WAL/journal is required to recover the copied file.
    if any(Path(str(target)+suffix).exists() for suffix in ("-wal","-shm","-journal")):
        raise RuntimeError("Unexpected SQLite backup sidecar")

def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()

def root_private_directory(path):
    if path.resolve() != path:
        raise RuntimeError("Unexpected symlink in backup directory")
    path.mkdir(mode=0o700, exist_ok=True)
    st = path.stat()
    if not stat.S_ISDIR(st.st_mode) or st.st_uid != 0 or st.st_mode & 0o077:
        raise RuntimeError("Backup directory must be root-owned and private")


def fsync_path(path):
    flags = os.O_RDONLY | (os.O_DIRECTORY if path.is_dir() else 0)
    fd = os.open(path, flags)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def publish(payload, current):
    """Atomic same-filesystem swap on Linux. Never remove unrelated directories."""
    for p in sorted(payload.rglob("*"), key=lambda p: len(p.parts), reverse=True):
        fsync_path(p)
    fsync_path(payload)
    if current.is_symlink():
        raise RuntimeError("Unexpected symlink at current")
    if current.exists():
        root_private_directory(current)
        manifest = current / "manifest.json"
        if (not manifest.is_file() or manifest.is_symlink()
                or json.loads(manifest.read_text()).get("format") != FORMAT):
            raise RuntimeError("Refusing to replace an unrecognized current backup")
        # RENAME_EXCHANGE swaps the directories without any missing-current interval.
        libc = ctypes.CDLL(None, use_errno=True)
        renameat2 = libc.renameat2
        renameat2.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_int,
                              ctypes.c_char_p, ctypes.c_uint]
        renameat2.restype = ctypes.c_int
        if renameat2(-100, os.fsencode(payload), -100, os.fsencode(current), 2):
            raise OSError(ctypes.get_errno(), "Atomic backup directory exchange failed")
    else:
        payload.rename(current)
    fsync_path(current.parent)
    fsync_path(payload.parent)


def configure_paths():
    global MEDIA, DATA, DEST
    if os.geteuid() != 0 or socket.gethostname().split(".")[0] != os.environ["EXPECTED_HOSTNAME"]:
        raise RuntimeError("Run as root on the configured G3 only")
    MEDIA = Path(os.environ["MEDIA_PATH"])
    DATA = Path(os.environ["DOCKER_BASE_PATH"])
    mount = Path(os.environ["MEDIA_MOUNT_POINT"])
    for p in (MEDIA, DATA, mount):
        if not p.is_absolute() or p.resolve() != p or not p.is_dir():
            raise RuntimeError("Invalid configured directory")
    if not os.path.ismount(mount) or not MEDIA.is_relative_to(mount):
        raise RuntimeError("Media mount is unavailable")
    if MEDIA.stat().st_dev != mount.stat().st_dev:
        raise RuntimeError("Media directory is on an unexpected filesystem")
    DEST = MEDIA / "backups/databases"
    if DEST.resolve() != DEST or not DEST.parent.is_dir():
        raise RuntimeError("Backup parent is missing or contains a symlink")
    root_private_directory(DEST)
    if DEST.stat().st_dev != MEDIA.stat().st_dev:
        raise RuntimeError("Backup destination is on an unexpected filesystem")


def backup_set(stage):
    payload = stage / "payload"
    payload.mkdir()
    report = []
    stamp = datetime.datetime.now(datetime.timezone.utc).isoformat()

    def attempt(label, relative, action):
        print("Backing up:", label, flush=True)
        target = payload / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        log = stage / ("diagnostic-%03d.txt" % len(report))
        try:
            action(target, log)
            if not target.is_file() or target.stat().st_size == 0:
                raise RuntimeError("Empty backup")
            report.append(dict(database=label, status="PASS", file=relative,
                               bytes=target.stat().st_size, sha256=digest(target)))
            print("PASS:", label, flush=True)
        except Exception as exc:
            # Do not expose SQL, credentials or raw command diagnostics in the journal.
            reason = str(exc) if type(exc) is RuntimeError else type(exc).__name__
            report.append(dict(database=label, status="FAIL", reason=reason))
            print("FAIL:", label, "(" + reason + ")", flush=True)

    attempt("RomM MariaDB", "sql/romm.sql.gz", mariadb)
    for container, name in [("bookorbit-db", "bookorbit"), ("ggrequestz-db", "ggrequestz")]:
        attempt(name + " PostgreSQL", "sql/" + name + ".dump",
                lambda target, log: postgres(container, name, target, log))

    optional = OPTIONAL + [str(p.relative_to(DATA)) for p in
                           DATA.glob("code-server/config/data/agentSessionData/*/session.db")]
    for rel in sorted(set(REQUIRED + optional)):
        source = DATA / rel
        if rel not in REQUIRED and not source.exists() and not source.is_symlink():
            report.append(dict(database=rel, status="SKIP", reason="optional file absent"))
            print("SKIP (optional file absent):", rel, flush=True)
            continue
        if rel in EMPTY_PLACEHOLDERS and empty_placeholder(source):
            report.append(dict(database=rel, status="SKIP", reason="empty placeholder"))
            print("SKIP (empty placeholder):", rel, flush=True)
            continue
        attempt(rel, "sqlite/" + rel, lambda target, log: sqlite_backup(source, target))

    passed = [r for r in report if r["status"] == "PASS"]
    failed = [r for r in report if r["status"] == "FAIL"]
    skipped = [r for r in report if r["status"] == "SKIP"]
    print(f"RESULT: {len(passed)} passed, {len(skipped)} skipped, {len(failed)} failed", flush=True)
    if failed:
        print("INCOMPLETE: previous verified export unchanged.", flush=True)
        return 1
    for r in passed:
        if digest(payload / r["file"]) != r["sha256"]:
            raise RuntimeError("Checksum mismatch")
    (payload / "manifest.json").write_text(json.dumps(
        dict(format=FORMAT, created_utc=stamp, host=socket.gethostname(), results=report,
             excluded=SKIPPED), indent=2) + "\n")
    (payload / "SHA256SUMS").write_text("".join(
        r["sha256"] + "  " + r["file"] + "\n" for r in passed))
    publish(payload, DEST / "current")
    print("COMPLETE: latest verified export set published.", flush=True)
    return 0


def main():
    os.umask(0o077)
    configure_paths()
    lock_dir = Path("/run/picaro-zerobyte-db")
    root_private_directory(lock_dir)
    with (lock_dir / "backup.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise RuntimeError("Another database export is already running") from None
        # The staging area is outside the Zerobyte /backups bind mount.
        with tempfile.TemporaryDirectory(prefix=".picaro-db-stage-", dir=MEDIA) as stage:
            return backup_set(Path(stage))


def cancel(signum, frame):
    raise SystemExit(1)


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, cancel)
    try:
        sys.exit(main())
    except Exception as exc:
        # Keep journal output non-sensitive.
        print("STOP:", str(exc) if type(exc) is RuntimeError else type(exc).__name__,
              file=sys.stderr, flush=True)
        sys.exit(1)

