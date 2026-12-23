# Homebridge in Docker on macOS

Run [Homebridge](https://homebridge.io) in Docker Desktop on a Mac, in a way that the Home app can find and pair it. Made for testing plugins.

## Start

You need [Docker Desktop](https://www.docker.com/products/docker-desktop/) and Python 3, which comes with the Xcode command line tools (`xcode-select --install`).

```bash
git clone https://github.com/Martvvliet/homebridge-docker-macos.git
cd homebridge-docker-macos
./start.sh
```

Open http://localhost:8581 and create a login. The Home app shows the bridge under **Add Accessory > More options**. Your iPhone has to be in the same network as the Mac. If the macOS firewall asks, allow incoming connections for Docker.

- `./stop.sh` stops Homebridge. Its data stays in `~/homebridge`.
- After restarting the Mac or Docker, run `./start.sh` again.
- Add a name for another container: `./start.sh plugin-test`, with its data in `~/plugin-test`. Two at the same time need their own ports, see the top of `start.sh`.

## Why not host networking?

On Linux, `--network host` is all you need. On a Mac, Docker runs in a small Linux virtual machine, and "host" is that machine and not the Mac. Open ports do reach the Mac, so the web page works, but the Home app can't find the bridge:

- Homebridge announces the address that it sees, such as `192.168.65.3`. That only exists inside the virtual machine, so an iPhone can't reach it.
- The announcements use port 5353, which macOS already uses itself. Docker then reports `failed to bind port`.

So `start.sh` uses normal Docker networking with fixed ports. The helper `announce.py` asks the container what it announces, and macOS announces the same with the address of the Mac. It follows changes by itself, such as a new accessory or another address of the Mac.

## Ports

Docker only passes on the ports that are set when the container is created:

| Port | For | Setting in `config.json` |
| --- | --- | --- |
| 8581 | the web page | `port` of the `config` platform |
| 51691 | the main bridge | `bridge.port` |
| 35974 | one child bridge | `_bridge.port` of the plugin |
| 52100-52110 | accessories that pair on their own, such as TVs | `ports` |

**Child bridges:** Homebridge gives a new child bridge a random port, which Docker doesn't pass on. Change its `_bridge.port` to 35974 in the JSON config and restart Homebridge. For more child bridges, add ports with `-p` in `start.sh`, then run `./stop.sh` and `docker rm homebridge`, and start again. The data is kept.

## Limits

- Matter is off for the main bridge, because the helper only announces HomeKit.
- Plugins reach devices by IP address, but can't search the network for them. Names that end in `.local` don't work either.

## Debugging

`<container name>.log` shows what is announced. To see what your iPhone sends, copy `hap-debug.json` to `~/homebridge/.uix-hb-service-homebridge-startup.json` and restart Homebridge. Remove that copy to turn it off.

## License

[MIT](LICENSE)
