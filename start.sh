#!/bin/bash
# Start Homebridge in Docker, and announce it so the Home app can find it.
# Creates the container the first time, with its data in ~/<container name>.
#
# Usage: ./start.sh [container name]   (default: homebridge)
#
# A second container needs other ports, only when it is created:
#   WEB=8582 BRIDGE=51692 CHILD=35975 FIRST=52120 LAST=52130 ./start.sh second
cd "$(dirname "$0")" || exit 1
name=${1:-homebridge}
data="$HOME/$name"
export WEB=${WEB:-8581} BRIDGE=${BRIDGE:-51691} CHILD=${CHILD:-35974} FIRST=${FIRST:-52100} LAST=${LAST:-52110}

[ "$(uname)" = Darwin ] || { echo "This is for macOS only. On Linux, use host networking instead."; exit 1; }
python3 -c "" 2>/dev/null || { echo "Python 3 is missing. Install it with: xcode-select --install"; exit 1; }
docker info >/dev/null 2>&1 || { echo "Docker isn't running. Start Docker Desktop first."; exit 1; }

if docker container inspect "$name" >/dev/null 2>&1; then
  docker start "$name" >/dev/null || exit 1
else
  mkdir -p "$data" || exit 1
  if [ -f "$data/config.json" ]; then
    echo "Using the settings in $data. Their ports must match the ones in start.sh."
  else
    python3 - "$data/config.json" "$name" <<'PY' || exit 1
import json, os, secrets, sys
port = lambda key: int(os.environ[key])
digits = "".join(str(secrets.randbelow(10)) for _ in range(8))
json.dump({
    "bridge": {
        "name": sys.argv[2],
        "username": "0E:" + ":".join("%02X" % secrets.randbelow(256) for _ in range(5)),
        "port": port("BRIDGE"),
        "pin": f"{digits[:3]}-{digits[3:5]}-{digits[5:]}",
        "advertiser": "bonjour-hap",
        "matter": {"port": 5535, "enabled": False},
    },
    "accessories": [],
    "platforms": [{"platform": "config", "name": "Config", "port": port("WEB")}],
    "ports": {"start": port("FIRST"), "end": port("LAST")},
}, open(sys.argv[1], "w"), indent=4)
PY
  fi
  echo "Creating the container $name. The first time, this downloads Homebridge."
  docker run -d --name "$name" --label "web=$WEB" \
    -p "$WEB:$WEB" -p "$BRIDGE:$BRIDGE" -p "$CHILD:$CHILD" -p "$FIRST-$LAST:$FIRST-$LAST" \
    -v "$data:/homebridge" homebridge/homebridge:latest >/dev/null || exit 1
fi

if [ -f "$name.pid" ] && ps -p "$(cat "$name.pid")" -o command= | grep -q announce.py; then
  echo "$name is already being announced."
else
  nohup python3 announce.py "$name" >"$name.log" 2>&1 </dev/null &
  echo $! >"$name.pid"
fi
web=$(docker container inspect "$name" --format '{{index .Config.Labels "web"}}')
echo "Homebridge is starting. Web page: http://localhost:${web:-8581}"
echo "Log of the announcements: $PWD/$name.log"
