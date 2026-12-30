"""Create one Zerobyte schedule; prompt for the API key without echoing it."""
import getpass
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request

NAME = "G3 Database Exports"
SOURCE = "/backups/databases"
ORIGIN = "http://host.docker.internal:8765"
BASE = "http://127.0.0.1:4096/api/v1"
BODY = '{"action":"prepare-databases"}'


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def main():
    if os.geteuid() != 0:
        raise SystemExit("Run with sudo on the G3")
    secret = Path("/etc/picaro-house/zerobyte-database/hook-secret").read_text().strip()
    if not re.fullmatch(r"[a-f0-9]{64}", secret):
        raise SystemExit("Invalid local hook credential")
    for env, expected in (("WEBHOOK_ALLOWED_ORIGINS", ORIGIN), ("WEBHOOK_TIMEOUT", "960")):
        result = subprocess.check_output(["docker", "exec", "zerobyte", "printenv", env],
                                         text=True, timeout=10).strip()
        if result != expected:
            raise SystemExit("Redeploy the updated Zerobyte Compose project first")
    for _ in range(6):
        result = subprocess.run(
            ["docker", "exec", "zerobyte", "wget", "-q", "-T", "5", "-O", "-",
             ORIGIN + "/healthz"], capture_output=True, timeout=10)
        if result.returncode == 0 and result.stdout.strip() == b"ready":
            break
        time.sleep(3)
    else:
        raise SystemExit("STOP: Container cannot reach the private database hook")
    key = getpass.getpass("Zerobyte API key: ").strip()
    if not key:
        raise SystemExit("API key required")

    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())

    def api(path, data=None):
        req = urllib.request.Request(
            BASE + path, data=json.dumps(data).encode() if data is not None else None,
            headers={"x-api-key": key, "Content-Type": "application/json"})
        try:
            with opener.open(req, timeout=60) as response:
                return json.load(response)
        except urllib.error.HTTPError as exc:
            raise SystemExit(f"STOP: {path}: HTTP {exc.code}") from None

    jobs = api("/backups")
    if any(j["name"] == NAME for j in jobs):
        raise SystemExit("Database job already exists; no changes made. Inspect it in Zerobyte.")
    saves = [j for j in jobs if (j.get("volume") or {}).get("name") == "Game Saves"]
    if len(saves) != 1 or not saves[0].get("repositoryId"):
        raise SystemExit("STOP: Cannot uniquely identify the Game Saves repository")
    matches = [v for v in api("/volumes") if v["name"] == NAME]
    if len(matches) > 1:
        raise SystemExit("STOP: Multiple matching database sources")
    if matches:
        source = matches[0]
        path = (source.get("config") or {}).get("path") or (source.get("sourceLocation") or {}).get("path")
        if path != SOURCE:
            raise SystemExit("STOP: Existing database source has a different path")
    else:
        source = api("/volumes", {"name": NAME, "sourceKind": "managed",
                                  "config": {"backend": "directory", "path": SOURCE}})
    if source.get("status") != "mounted":
        raise SystemExit("STOP: Database source is not mounted")
    job = api("/backups", {
        "name": NAME, "volumeId": source["id"], "repositoryId": saves[0]["repositoryId"],
        "enabled": True, "cronExpression": "30 1 * * *", "includePaths": ["current"],
        "retentionPolicy": {"keepLast": 3, "keepDaily": 7, "keepWeekly": 4,
                            "keepMonthly": 12, "keepYearly": 5},
        "backupWebhooks": {"pre": {"url": ORIGIN + "/database-backup",
                                   "headers": ["X-Zerobyte-Hook-Secret: " + secret],
                                   "body": BODY}, "post": None},
    })
    print("CREATED:", job["name"])
    print("Enabled:", job["enabled"])
    print("Schedule:", job["cronExpression"])
    print("No immediate backup requested.")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        # Never print API responses, headers, or credentials.
        print("STOP:", type(exc).__name__, file=sys.stderr)
        sys.exit(1)
