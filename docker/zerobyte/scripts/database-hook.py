"""Private, fixed-action Zerobyte pre-backup receiver on the Docker host."""
import hmac
import ipaddress
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer

PORT = 8765
EXPORT = Path(__file__).resolve().with_name("database-backup.py")
SECRET_HEADER = "X-Zerobyte-Hook-Secret"
BODY = b'{"action":"prepare-databases"}'
EXPORT_TIMEOUT = 900


def docker_json(*args):
    return json.loads(subprocess.check_output(
        ["docker", *args], stderr=subprocess.DEVNULL, timeout=10))


def bridge_address():
    networks = docker_json("network", "inspect", "bridge")
    gateways = [ipaddress.ip_address(c["Gateway"]) for c in networks[0]["IPAM"]["Config"]
                if c.get("Gateway")]
    ipv4 = [a for a in gateways if a.version == 4 and a.is_private and not a.is_loopback]
    if len(ipv4) != 1:
        raise RuntimeError("Expected exactly one private IPv4 Docker bridge gateway")
    return str(ipv4[0])


def allowed_client(ip):
    try:
        networks = docker_json("inspect", "--format", "{{json .NetworkSettings.Networks}}", "zerobyte")
        return ip == networks["proxynet"]["IPAddress"]
    except (KeyError, ValueError, OSError, subprocess.SubprocessError):
        return False


def run_export():
    process = subprocess.Popen([sys.executable, str(EXPORT)], start_new_session=True)
    try:
        return process.wait(timeout=EXPORT_TIMEOUT) == 0
    except subprocess.TimeoutExpired:
        print("Database export exceeded its time limit", flush=True)
        try:
            os.killpg(process.pid, signal.SIGTERM)
            process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
        except ProcessLookupError:
            process.wait()
        return False


class HookServer(HTTPServer):
    allow_reuse_address = True
    request_queue_size = 4

    def get_request(self):
        sock, address = super().get_request()
        sock.settimeout(10)
        return sock, address

    def handle_error(self, request, client_address):
        # Do not print untrusted HTTP headers, request bodies or tracebacks.
        print("Database hook connection error", flush=True)


class HookHandler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def respond(self, status, message):
        payload = (message + "\n").encode()
        self.send_response(status)
        self.send_header("Content-Type", "text/plain")
        self.send_header("Content-Length", str(len(payload)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(payload)

    def do_GET(self):
        if self.path == "/healthz" and allowed_client(self.client_address[0]):
            self.respond(200, "ready")
        else:
            self.respond(404, "Not found")

    def do_POST(self):
        if self.path != "/database-backup":
            self.respond(404, "Not found")
            return
        tokens = self.headers.get_all(SECRET_HEADER, [])
        if (len(tokens) != 1 or not hmac.compare_digest(
                tokens[0].encode("utf-8"), self.server.secret)
                or not allowed_client(self.client_address[0])):
            self.respond(403, "Forbidden")
            return
        lengths = self.headers.get_all("Content-Length", [])
        if (self.headers.get("Transfer-Encoding") is not None or lengths != [str(len(BODY))]
                or self.rfile.read(len(BODY)) != BODY):
            self.respond(400, "Invalid request")
            return
        try:
            success = run_export()
        except (OSError, subprocess.SubprocessError):
            success = False
        self.respond(200 if success else 503,
                     "Verified exports ready" if success else "Database preparation failed")


def main():
    if os.geteuid() != 0:
        raise RuntimeError("Expected root host service")
    credentials = Path(os.environ["CREDENTIALS_DIRECTORY"])
    secret = (credentials / "hook-secret").read_bytes().strip()
    if not re.fullmatch(rb"[a-f0-9]{64}", secret):
        raise RuntimeError("Invalid webhook credential")
    address = bridge_address()
    with HookServer((address, PORT), HookHandler) as server:
        server.secret = secret
        print(f"Database hook listening on Docker bridge at {address}:{PORT}", flush=True)
        server.serve_forever()


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("Database hook failed:", type(exc).__name__, file=sys.stderr, flush=True)
        sys.exit(1)
