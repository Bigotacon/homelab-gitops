#!/usr/bin/env python3
"""Read-only Linux Compose port preflight. Run on the target Docker host."""
import argparse
import ipaddress
import json
import subprocess
import sys

def run(*args):
    p = subprocess.run(args, text=True, capture_output=True, check=True)
    return p.stdout

def overlap(a, b):
    if not a or not b or a == "::" or b == "::":
        return True
    x, y = ipaddress.ip_address(a), ipaddress.ip_address(b)
    return x == y or (x.version == y.version and (x.is_unspecified or y.is_unspecified))

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--project", required=True)
    parser.add_argument("--file", required=True)
    parser.add_argument("--env-file", action="append", default=[])
    args = parser.parse_args()
    cmd = ["docker", "compose", "-p", args.project, "-f", args.file]
    for path in args.env_file:
        cmd += ["--env-file", path]
    config = json.loads(run(*cmd, "config", "--format", "json"))
    ids = run("docker", "ps", "-q").split()
    containers = json.loads(run("docker", "inspect", *ids)) if ids else []
    desired = []
    for service, spec in config["services"].items():
        if spec.get("network_mode") == "host":
            raise ValueError("Host networking requires manual port audit")
        for p in spec.get("ports", []):
            if not p.get("published"):
                raise ValueError("Dynamic published port requires manual audit")
            port = int(p["published"])
            desired.append((service, p.get("host_ip", ""), port, p.get("protocol", "tcp")))
    errors = []
    for i, (service, ip, port, proto) in enumerate(desired):
        for other, oip, op, opr in desired[:i]:
            if port == op and proto == opr and overlap(ip, oip):
                errors.append(f"{service}: conflicts with {other} on {port}/{proto}")
        owned = False
        for c in containers:
            labels = c["Config"].get("Labels") or {}
            same = labels.get("com.docker.compose.project") == args.project and labels.get("com.docker.compose.service") == service
            for key, bindings in (c["NetworkSettings"].get("Ports") or {}).items():
                if key.split("/")[-1] != proto:
                    continue
                for binding in bindings or []:
                    if int(binding["HostPort"]) == port and overlap(ip, binding["HostIp"]):
                        if same and ip == binding["HostIp"]:
                            owned = True
                        elif not same:
                            errors.append(f"{service}: {port}/{proto} occupied by {c['Name']}")
        # Kernel bind test also catches native listeners; skip only exact owned bindings.
        if not owned:
            import socket
            addresses = [ip] if ip else ["0.0.0.0", "::"]
            for addr in addresses:
                try:
                    with socket.socket(socket.AF_INET6 if ":" in addr else socket.AF_INET,
                                       socket.SOCK_DGRAM if proto == "udp" else socket.SOCK_STREAM) as sock:
                        sock.bind((addr, port))
                except OSError as exc:
                    errors.append(f"{service}: cannot bind {addr}:{port}/{proto}: {exc.strerror}")
    if errors:
        print("\n".join("FAIL: " + e for e in errors), file=sys.stderr)
        return 1
    print("PASS: published port preflight")
    return 0

if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, KeyError, OSError, subprocess.CalledProcessError):
        print("FAIL: unable to validate effective Compose configuration or local Docker state", file=sys.stderr)
        sys.exit(1)
