#!/usr/bin/env python3
"""Announce the HomeKit bridges in a Docker container from macOS itself.

Homebridge in Docker Desktop announces an address inside Docker's virtual
machine, which an iPhone can't reach. This asks the container what it is
announcing, and announces the same thing with this Mac's address instead.
"""
import re, shlex, signal, subprocess, sys, time

CONTAINER = sys.argv[1] if len(sys.argv) > 1 else "homebridge"
INTERVAL = 5       # seconds between checks
MAX_MISSES = 4     # checks a bridge may be missing before it is withdrawn


def run(*cmd):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=15)
        return r.stdout if r.returncode == 0 else ""
    except subprocess.TimeoutExpired:
        return ""


def mac_address():
    m = re.search(r"interface: (\S+)", run("route", "-n", "get", "default"))
    for iface in ([m.group(1)] if m else []) + ["en0"]:
        ip = run("ipconfig", "getifaddr", iface).strip()
        if ip:
            return iface, ip
    return None


def unescape(name):
    raw = re.sub(rb"\\(\d{3})", lambda m: bytes([int(m.group(1))]), name.encode())
    return re.sub(rb"\\(.)", rb"\1", raw).decode("utf-8", "replace")


def container_addresses():
    return run("docker", "inspect", CONTAINER, "--format",
               "{{range .NetworkSettings.Networks}}{{.IPAddress}} {{end}}").split()


def bridges():
    """{id: (name, port, txt)} as announced by the container."""
    found, own = {}, container_addresses()
    out = run("docker", "exec", CONTAINER, "timeout", "8",
              "avahi-browse", "-rptk", "_hap._tcp")
    for line in out.splitlines():
        f = line.split(";", 9)
        # Containers in the same Docker network also hear each other
        if len(f) < 10 or f[0] != "=" or f[7] not in own:
            continue
        txt = tuple(sorted(shlex.split(f[9])))
        ident = next((t[3:] for t in txt if t.startswith("id=")), None)
        if ident:
            found[ident] = (unescape(f[3]), f[8], txt)
    return found


active = {}   # id -> (wanted, process)
misses = {}


def withdraw(ident):
    wanted, proc = active.pop(ident)
    proc.terminate()
    proc.wait()
    print("withdrawn:", wanted[0], flush=True)


def stop(*_):
    for ident in list(active):
        withdraw(ident)
    sys.exit(0)


signal.signal(signal.SIGTERM, stop)
signal.signal(signal.SIGINT, stop)

while True:
    net, seen = mac_address(), bridges()
    for ident in list(active):
        misses[ident] = 0 if ident in seen else misses.get(ident, 0) + 1
        if misses[ident] >= MAX_MISSES:
            withdraw(ident)
    if net:
        iface, ip = net
        for ident, (name, port, txt) in seen.items():
            wanted = (name, port, txt, iface, ip)
            if ident in active:
                if active[ident][0] == wanted and active[ident][1].poll() is None:
                    continue
                withdraw(ident)
            host = "docker-" + ident.replace(":", "") + ".local"
            proc = subprocess.Popen(
                ["dns-sd", "-i", iface, "-P", name, "_hap._tcp", "local", port,
                 host, ip, *txt],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            active[ident] = (wanted, proc)
            print(f"announcing: {name} at {ip}:{port}", flush=True)
    time.sleep(INTERVAL)
