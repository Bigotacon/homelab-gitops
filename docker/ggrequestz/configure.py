"""Run from WSL or Ubuntu with access to the local Docker daemon."""
import argparse
import getpass
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys
import time
from urllib.parse import quote

ENV = Path(__file__).resolve().with_name(".env")
FIELDS = ("GG_SESSION", "GG_DB_PASSWORD", "GG_IGDB_ID", "GG_IGDB_SECRET",
          "GG_ROMM_TOKEN", "GG_ROMARR_KEY")


def run(*args, data=""):
    return subprocess.run(args, input=data, text=True, capture_output=True,
                          timeout=25, check=True).stdout.strip()


def wait(names):
    for _ in range(40):
        rows = json.loads(run("docker", "inspect", *names))
        if all(c["State"]["Running"] and
               c["State"].get("Health", {}).get("Status", "healthy") == "healthy"
               for c in rows):
            return {c["Name"].lstrip("/"): c for c in rows}
        time.sleep(3)
    raise TimeoutError


def environment(container):
    return dict(item.split("=", 1) for item in container["Config"]["Env"] if "=" in item)


def require(condition):
    if not condition:
        raise ValueError


def mounts(containers):
    def source(name, path):
        return next(m["Source"] for m in containers[name]["Mounts"]
                    if m["Destination"] == path and m["RW"] and m["Type"] == "bind")

    require(source("romarr", "/roms") == source("romm", "/romm/library/roms"))
    require(source("romarr", "/downloads") == source("qbittorrent", "/data/downloads"))
    vpn = containers["gluetun"]
    client = containers["qbittorrent"]
    require(client["HostConfig"]["NetworkMode"] in
            ("container:" + vpn["Id"], "container:gluetun"))
    require(environment(client)["WEBUI_PORT"] == "8081")
    for name in ("romarr", "romm", "gluetun"):
        require("proxynet" in containers[name]["NetworkSettings"]["Networks"])


def existing(path):
    values = {}
    for line in path.read_text().splitlines():
        if line.strip() and not line.startswith("#"):
            key, value = line.split("=", 1)
            require(key in FIELDS and key not in values)
            require(value and not value.startswith("replace-"))
            values[key] = value
    require(set(values) == set(FIELDS))
    return values


def prepare(path, romm, key):
    if path.exists():
        values = existing(path)
        require(values["GG_ROMARR_KEY"] == key)
        return values
    token = os.getenv("GG_ROMM_TOKEN") or getpass.getpass("RomM Client API Token (roms.read): ")
    values = dict(zip(FIELDS, (secrets.token_hex(48), secrets.token_hex(32),
                               romm["IGDB_CLIENT_ID"], romm["IGDB_CLIENT_SECRET"], token, key)))
    require(all(re.fullmatch(r"[A-Za-z0-9._~%=-]+", v) for v in values.values()))
    with os.fdopen(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w") as out:
        for name, value in values.items():
            print(name, value, sep="=", file=out)
    return values


# Run probes in the sender's network namespace. Never pass secrets in argv.
PROBE = """
const e = process.env;
const webhook = new URL(e.REQUEST_WEBHOOK_URL);
async function check(url, headers) {
  const r = await fetch(url, {headers, redirect:'error', signal:AbortSignal.timeout(8000)});
  if (!r.ok) throw Error();
  return r.json();
}
const page = await check(e.ROMM_SERVER_URL+'/api/roms?group_by_meta_id=false&limit=1&offset=0',
                         {Authorization:'Bearer '+e.ROMM_API_TOKEN});
if (!Array.isArray(page.items)) throw Error();
const headers = {'X-Api-Key':webhook.searchParams.get('apikey')};
await check(webhook.origin+'/api/v1/game?limit=1', headers);
const spec = await check(webhook.origin+'/api/v1/openapi.json', headers);
if (!spec.paths[webhook.pathname]?.post) throw Error();
"""

APPROVE = """
import fs from 'node:fs';
const cookie = fs.readFileSync(0,'utf8').trim();
const r = await fetch('http://127.0.0.1:3000/admin/api/settings/update', {
  method:'POST', redirect:'error',
  headers:{'Content-Type':'application/json', Origin:process.env.ORIGIN,
           Cookie:'basic_auth_session='+cookie},
  body:JSON.stringify({settings:{'request.auto_approve':'true'}})
});
if (!r.ok || !(await r.json()).updated_settings.includes('request.auto_approve')) throw Error();
"""


def approval_enabled():
    return run("docker", "exec", "ggrequestz-db", "psql", "-U", "ggrequestz", "-Atc",
               "SELECT value FROM ggr_system_settings WHERE key='request.auto_approve'") == "true"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify", action="store_true")
    parser.add_argument("--auto-approve", action="store_true", help="Enable globally after admin setup")
    parser.add_argument("--platform", default="Game Boy Advance")
    args = parser.parse_args()
    stage = "Docker and dependency readiness"
    try:
        deps = wait(["romarr", "romm", "qbittorrent", "gluetun"])
        stage = "shared media mounts, proxynet and VPN namespace"
        mounts(deps)
        print("PASS dependency readiness and", stage)
        stage = "ROMarr platform mapping"
        slug = run("docker", "exec", "romarr", "python", "-c",
                   "import sys; from romarr.platforms import resolve; print(resolve(sys.argv[1]).slug)",
                   args.platform)
        require(re.fullmatch("[a-zA-Z0-9_-]+", slug))
        print("PASS ROMarr platform maps to", slug)
        stage = "ROMarr key discovery (check mounted config)"
        arr = environment(deps["romarr"])
        raw = arr.get("ROMARR_API_KEY") or run(
            "docker", "exec", "romarr", "python", "-c",
            "import json,os; print(json.load(open(os.getenv('ROMARR_DATA',"
            "'/config/romarr.json')))['settings']['_api_key'])")
        key = quote(raw, safe="")
        require(key)
        if not (args.verify or args.auto_approve):
            stage = "private .env (check IGDB, token or stale values)"
            if not ENV.exists():
                names = run("docker", "ps", "-a", "--format", "{{.Names}}").splitlines()
                require(not set(names).intersection({"ggrequestz", "ggrequestz-db"}))
            prepare(ENV, environment(deps["romm"]), key)
            print("PASS private .env preserved or created")
            stage = "Compose validation"
            run("docker", "compose", "--env-file", str(ENV.parents[2] / ".env"),
                "--env-file", str(ENV), "-f", str(ENV.with_name("docker-compose.yml")),
                "config", "--quiet")
            print("PASS Compose")
            print("SKIPPED live checks until deployment. Create native admin and run --verify.")
            return 0
        stage = "GG Requestz, PostgreSQL and Redis readiness"
        live = wait(["ggrequestz", "ggrequestz-db", "ggrequestz-cache"])
        app = environment(live["ggrequestz"])
        stage = "persistent database mount and write permissions"
        require(any(m["Destination"] == "/var/lib/postgresql/data" and m["RW"] and
                    m["Type"] == "bind" for m in live["ggrequestz-db"]["Mounts"]))
        run("docker", "exec", "-u", "postgres", "ggrequestz-db", "test", "-w",
            "/var/lib/postgresql/data")
        stage = "running webhook destination and credential"
        require(app["REQUEST_WEBHOOK_URL"] ==
                "http://romarr:6868/api/v1/webhook/ggrequestz?apikey=" + key)
        require(app["ROMM_SERVER_URL"] == "http://romm:8080")
        stage = "RomM library, ROMarr API and webhook schema"
        node = ("docker", "exec", "-i", "ggrequestz", "node", "--input-type=module", "-e")
        run(*node, PROBE)
        print("PASS healthy stack and", stage)
        stage = "Traefik HTTPS health (check DNS and certificate)"
        require(app["ORIGIN"].startswith("https://ggrequestz."))
        require(run("curl", "--max-time", "12", "-sS", "-o", "/dev/null", "-w",
                    "%{http_code}", app["ORIGIN"] + "/api/health") == "200")
        print("PASS HTTPS")
        stage = "approval setting (check native admin session)"
        if args.auto_approve and not approval_enabled():
            cookie = getpass.getpass("Native admin basic_auth_session cookie value: ")
            run(*node, APPROVE, data=cookie)
            require(approval_enabled())
        print("PASS global auto-approval", "enabled" if approval_enabled() else "disabled")
        print("SKIPPED request delivery, acquisition and restart. Follow README acceptance checks.")
        return 0
    except Exception:
        print("FAIL", stage)
        print("SKIPPED remaining checks")
        return 1


if __name__ == "__main__":
    sys.exit(main())
