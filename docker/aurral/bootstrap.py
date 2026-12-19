"""Run from a trusted checkout on the Docker host with Python 3.10+."""
import fcntl
import getpass
import http.client
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import socket
import ssl
import sys
import time
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
MUSIC = "/data/music"
LIBRARY = "/data/downloads/aurral"
BASE = {"aurral": "http://127.0.0.1:3001/api", "lidarr": "http://lidarr:8686",
        "jellyfin": "http://jellyfin:8096"}
HEALTH = "/health/bootstrap"
results = {}
values = {}
headers = {name: {} for name in BASE}


class Problem(Exception):
    """Only use fixed, non-sensitive messages."""


def require(condition, message):
    if not condition:
        raise Problem(message)


def check(name, fn):
    try:
        note = fn()
        results[name] = note or "PASS"
        return True
    except Problem as exc:
        results[name] = "FAIL " + str(exc)
    except subprocess.TimeoutExpired:
        results[name] = "FAIL Docker timed out"
    except Exception:
        results[name] = "FAIL check Docker access, service logs and API version"
    return False


def docker(*args, data=None):
    proc = subprocess.run(["docker", *args], input=data, capture_output=True,
                          text=True, timeout=45)
    require(not proc.returncode, "check Docker context, permissions and container state")
    return proc.stdout


# Run requests from the deployed network. Never put request data in argv.
FETCH = """
(async () => {
  const [url,method,headers,body] = JSON.parse(require('fs').readFileSync(0,'utf8'));
  const res = await fetch(url,{method,headers,redirect:'manual',
    body:body===null?undefined:JSON.stringify(body), signal:AbortSignal.timeout(35000)});
  console.log(JSON.stringify([res.status,res.ok?await res.text():'']));
})().catch(()=>process.exit(1))
"""


def call(name, path, method="GET", body=None):
    fields = {**headers[name], "Content-Type": "application/json"}
    payload = json.dumps([BASE[name] + path, method, fields, body])
    status, raw = json.loads(docker("exec", "-i", "aurral", "node", "-e", FETCH, data=payload))
    require(200 <= status < 300, f"{name} {method} {path} HTTP {status} (check auth/version)")
    return json.loads(raw) if raw else None


def api(*args):
    return call("aurral", *args)


def read_env(path):
    if path.is_file():
        for line in path.read_text().splitlines():
            key, _, val = line.removeprefix("export ").partition("=")
            if key.strip() in ALLOWED:
                values[key.strip()] = val.strip().strip("'").strip('"')


ALLOWED = {"DOCKER_BASE_PATH", "AURRAL_USERNAME", "AURRAL_PASSWORD", "LIDARR_API_KEY",
           "JELLYFIN_USERNAME", "JELLYFIN_PASSWORD", "JELLYFIN_AURRAL_API_KEY",
           "TICKETMASTER_API_KEY"}


def inspect_stack():
    global hostname
    read_env(HERE.parents[1] / ".env")
    state = {}
    docker("network", "inspect", "proxynet", "--format", "{{.Name}}")
    for name in BASE:
        folder = HERE.parent / name
        read_env(folder / ".env")
        file = folder / "docker-compose.yml"
        if file.exists():
            require(f"container_name: {name}" in file.read_text(), "review changed Compose names")
        info = json.loads(docker("inspect", "--type", "container", name))[0]
        require(info["State"]["Running"] and "proxynet" in info["NetworkSettings"]["Networks"],
                name + " must be running on proxynet")
        for field in info["Config"]["Env"]:
            key, _, value = field.partition("=")
            if key in ALLOWED and key.startswith(name.upper() + "_"):
                values.setdefault(key, value)
        state[name] = {m["Destination"]: m for m in info["Mounts"]}
        if name == "aurral":
            env = dict(x.split("=", 1) for x in info["Config"]["Env"] if "=" in x)
            rule = info["Config"]["Labels"]["traefik.http.routers.aurral.rule"]
            hostname = re.fullmatch(r"Host\(`(aurral\.[A-Za-z0-9.-]+)`\)", rule)[1]
    values.update({k: os.environ[k] for k in ALLOWED if os.getenv(k)})
    a = state["aurral"]

    uid, gid = env["PUID"], env["PGID"]
    require(uid.isdecimal() and gid.isdecimal(), "check numeric PUID and PGID")
    docker("exec", "-u", uid + ":" + gid, "aurral", "sh", "-c",
           "test -w /config && test -w /data/downloads/aurral && test -r /data/music")
    require(a["/config"]["RW"] and a[LIBRARY]["RW"] and not a[MUSIC]["RW"],
            "check Aurral bind permissions")
    require(all(m[MUSIC]["Source"] == a[MUSIC]["Source"] for m in state.values()),
            "music mounts differ across services")


def ready():
    for _ in range(60):
        status = docker("inspect", "-f", "{{.State.Health.Status}}", "aurral").strip()
        if status == "healthy":
            info = api(HEALTH)
            require(info["api"] and isinstance(info["onboardingRequired"], bool),
                    "missing Pocket bootstrap fields")
            return
        time.sleep(2)
    raise Problem("Aurral unhealthy after 120s, check ownership and startup logs")


def routed():
    try:
        conn = http.client.HTTPSConnection(hostname, timeout=8)
        conn.request("GET", "/api" + HEALTH)
        resp = conn.getresponse()
        require(resp.status == 200 and json.load(resp)["api"] == api(HEALTH)["api"],
                "check router and upstream")
    except ssl.SSLError:
        raise Problem("check DuckDNS certificate and host trust")
    except (TimeoutError, ConnectionError, socket.gaierror):
        return "SKIP check split DNS and Traefik from a client"


def credentials():
    require(values.get("AURRAL_PASSWORD") or sys.stdin.isatty(), "use a terminal or private environment")
    user = values.get("AURRAL_USERNAME") or input("Aurral admin username: ").strip()
    password = values.get("AURRAL_PASSWORD") or getpass.getpass("Aurral admin password: ")
    require(user and password, "nonempty credentials required")
    return user, password


def login(user, password):
    fresh = api(HEALTH)["onboardingRequired"] is True
    if fresh:
        session = api("/onboarding/complete", "POST", {
            "authUser": user, "authPassword": password, "downloadFolderPath": LIBRARY,
            "security": {"localNetworkBypass": {"enabled": False}}})
    else:
        session = api("/auth/login", "POST", {"username": user, "password": password})
    require(session.get("token"), "native session missing")
    headers["aurral"]["Authorization"] = "Bearer " + session["token"]
    me = api(HEALTH)["user"]
    require(me["role"] == "admin" and me["username"].casefold() == user.casefold(),
            "native administrator required")
    if fresh:
        api("/settings", "POST", {"integrations": {"ytdlp": {"enabled": False}}})
        require(api("/settings")["integrations"]["ytdlp"]["enabled"] is False,
                "disable yt-dlp under Downloads before requesting music")


def library():
    path = "/library/files/read-only-folders"
    folders = api(path)["folders"]
    if not any(f["path"] == MUSIC for f in folders):
        folders = api(path, "POST", {"path": MUSIC})["folders"]
    require(any(f["path"] == MUSIC and f["readable"] for f in folders),
            "verify music permissions for PUID/PGID")


def lidarr_key():
    try:
        xml = docker("exec", "lidarr", "cat", "/config/config.xml")
    except Problem:
        base = values.get("DOCKER_BASE_PATH")
        file = Path(base or "/") / "lidarr/library/config.xml"
        xml = file.read_text() if base and file.is_file() else "<Config/>"
    key = ET.fromstring(xml).findtext("ApiKey") or values.get("LIDARR_API_KEY")
    require(key, "Lidarr config.xml or LIDARR_API_KEY required")
    return key.strip()


def lidarr():
    key = lidarr_key()
    headers["lidarr"]["X-Api-Key"] = key
    roots = call("lidarr", "/api/v1/rootfolder")
    root = next((r for r in roots if r["path"].rstrip("/") == MUSIC), None)
    require(root, "set Lidarr root folder to /data/music or review custom mapping")
    for profile in ("quality", "metadata"):
        profiles = call("lidarr", "/api/v1/" + profile + "profile")
        require(root["default" + profile.title() + "ProfileId"] in {p["id"] for p in profiles},
                "choose a valid Lidarr root default " + profile + " profile")

    def installed():
        return next((p for p in api("/plugins")["plugins"] if p["id"] == "lidarr"), None)

    plugin = installed()
    new = plugin is None
    if new:
        api("/plugins/catalog/install", "POST", {"id": "lidarr"})
        plugin = installed()
    require(plugin and not plugin.get("error"), "check Settings > Plugins > Lidarr")
    require(plugin.get("sourceUrl") == "https://github.com/lklynet/aurral-plugins",
            "verify official Lidarr plugin source under Plugins")
    config = plugin["settings"]
    url = BASE["lidarr"]
    if not config.get("url") and not config.get("apiKey"):
        require(plugin["manifest"]["repository"] == "https://github.com/lklynet/aurral-plugins",
                "check official plugin origin")
        settings = {"url": url, "apiKey": key}
        if not config.get("rootFolder"):
            settings["rootFolder"] = root["path"]
        patch = {"settings": settings}
        if new:
            patch["priority"] = 1
        api("/plugins/lidarr", "PUT", patch)
    else:
        require(config.get("url", "").rstrip("/") == url and config.get("apiKey"),
                "preserved partial or custom Lidarr settings, review plugin")
    api("/plugins/lidarr/test", "POST", {})
    if new:
        api("/plugins/lidarr", "PUT", {"enabled": True})
    if not installed()["enabled"]:
        return "SKIP tested but disabled, enable Lidarr under Plugins after review"


def discovery():
    current = api("/settings")["integrations"]
    key = values.get("TICKETMASTER_API_KEY")
    if (key and not api(HEALTH).get("ticketmasterConfigured")
            and not (current.get("ticketmaster") or {}).get("apiKey")):
        api("/settings", "POST", {"integrations": {"ticketmaster": {"apiKey": key}}})
        require(api(HEALTH).get("ticketmasterConfigured"), "check optional Ticketmaster key")
    return "PASS native discovery defaults retained (no external search performed)"


def jf(path, *args):
    return call("jellyfin", path, *args)


def jelly_login(user, password):
    auth = ('MediaBrowser Client="Aurral Bootstrap", Device="Docker", '
            'DeviceId="aurral-bootstrap-' + os.urandom(8).hex() + '", Version="1"')
    headers["jellyfin"]["Authorization"] = auth
    token = values.get("JELLYFIN_AURRAL_API_KEY")
    if not token:
        session = jf("/Users/AuthenticateByName", "POST", {
            "Username": user, "Pw": values.get("JELLYFIN_PASSWORD") or password})
        token = session["AccessToken"]
    require(token, "check Jellyfin administrator login")
    headers["jellyfin"]["Authorization"] += f', Token="{token}"'


def jelly_library():
    require(any(x.get("CollectionType") == "music" and
                MUSIC in [p.rstrip("/") for p in x["Locations"]]
                for x in jf("/Library/VirtualFolders")),
            "add /data/music to a Jellyfin Music library")


def history(user):
    for server in api("/history-servers")["servers"]:
        if server["provider"] == "jellyfin":
            require(not server.get("lastError"), "review existing Jellyfin sync error in Listening")
            return "SKIP existing Jellyfin history connection retained"
    if not any(p["Name"] == "Playback Reporting" and p.get("Status") == "Active"
               for p in jf("/Plugins")):
        return "SKIP optional history needs active Playback Reporting, restart Jellyfin and rerun"
    key = values.get("JELLYFIN_AURRAL_API_KEY")
    if not key:
        listing = jf("/Auth/Keys")
        require(len(listing["Items"]) == listing["TotalRecordCount"], "incomplete key list")
        existing = [x for x in listing["Items"] if x["AppName"].casefold() == "aurral"]
        require(len(existing) <= 1, "multiple Aurral keys, select JELLYFIN_AURRAL_API_KEY")
        if not existing:
            jf("/Auth/Keys?app=Aurral", "POST")
            existing = [x for x in jf("/Auth/Keys")["Items"] if x["AppName"] == "Aurral"]
        require(len(existing) == 1 and existing[0].get("IsActive", True),
                "review dedicated Aurral key in Jellyfin")
        key = existing[0]["AccessToken"]
    require(key, "dedicated Jellyfin key unavailable")
    result = api("/history-servers/jellyfin", "PUT",
                 {"url": BASE["jellyfin"], "username": user, "secret": key})
    require(result["server"]["provider"] == "jellyfin", "review Listening > Jellyfin")


def run():
    names = ["Docker/network/storage", "Health and Pocket contract", "Traefik HTTPS",
             "Native admin", "Read-only music", "Discovery", "Lidarr profiles and plugin",
             "Jellyfin auth", "Jellyfin Music library", "Jellyfin listening history",
             "Jellyfin logout", "Aurral logout"]
    results.update(dict.fromkeys(names, "SKIP prerequisite missing"))
    if not check(names[0], inspect_stack) or not check(names[1], ready):
        return
    check(names[2], routed)
    user, password = credentials()
    try:
        if not check(names[3], lambda: login(user, password)):
            return
        music_ok = check(names[4], library)
        check(names[5], discovery)
        if music_ok:
            check(names[6], lidarr)
        jf_user = values.get("JELLYFIN_USERNAME") or user
        if check(names[7], lambda: jelly_login(jf_user, password)):
            check(names[8], jelly_library)
            check(names[9], lambda: history(jf_user))
            if values.get("JELLYFIN_AURRAL_API_KEY"):
                results[names[10]] = "SKIP using dedicated key"
            else:
                check(names[10], lambda: jf("/Sessions/Logout", "POST") and None)
    finally:
        if headers["aurral"]:
            check(names[11], lambda: api("/auth/logout", "POST", {}) and None)


def local_wrapper():
    import tempfile
    values.update({k: os.environ[k] for k in ALLOWED if os.getenv(k)})
    user, password = credentials()
    with tempfile.NamedTemporaryFile(mode="w", prefix="aurral-", dir="/tmp",
                                     suffix=".sh", delete=False) as fp:
        fp.write("#!/bin/sh\nset -eu\n")
        fp.write("export AURRAL_USERNAME=" + shlex.quote(user) + "\n")
        fp.write("export AURRAL_PASSWORD=" + shlex.quote(password) + "\n")
        fp.write('rm -- "$0"\nexec python3 ' + shlex.quote(str(Path(__file__).resolve())) + "\n")
    print("Run once with sh " + fp.name)


if __name__ == "__main__":
    try:
        if sys.argv[1:] == ["--make-local"]:
            local_wrapper()
            sys.exit(0)
        require(len(sys.argv) == 1, "use no options or --make-local")
        with open(__file__, "rb") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            run()
    except Problem as exc:
        results["Setup"] = "FAIL " + str(exc)
    except (Exception, KeyboardInterrupt):
        results["Setup"] = "FAIL check terminal, Docker access and concurrent runs"
    for name, line in results.items():
        print(f"{name}: {line}")
    sys.exit(int(any(line.startswith("FAIL") for line in results.values())))
