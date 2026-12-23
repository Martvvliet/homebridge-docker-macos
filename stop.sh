#!/bin/bash
# Stop announcing, then stop the Homebridge container. Its data is kept.
# Usage: stop.sh [container name]   (default: homebridge)
cd "$(dirname "$0")" || exit 1
name=${1:-homebridge}
if [ -f "$name.pid" ] && ps -p "$(cat "$name.pid")" -o command= | grep -q announce.py; then
  kill "$(cat "$name.pid")"
fi
rm -f "$name.pid"
docker stop "$name"
