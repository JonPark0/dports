## v2.7.1

### Highlights
- Fixes containers being offered for recreation again and again on the containerd image store (the default since Docker 29): when a tag's multi-platform index changes but the image for this host's platform stays the same, Compose has nothing to recreate, and dports no longer lists them as outdated.

### Notes
- Tag: `v2.7.1`
- Uses `docker image inspect --platform` (checked on Docker 29). Where it is not available, and on the classic image store, dports behaves as before.

## v2.7.0

### Highlights
- `dports log on` records what each `dports update` run did in `~/.local/state/dports/update.log`: image checks with the digests compared and the registry's answer, pulls with the image before and after, and recreates with the command, its output and exit status. `dports log show` prints the last run. Off by default; with logging off nothing is written.
- After recreating, dports checks that each container runs the image its tag points to, and reports `failed` when it does not, instead of `recreated`.

### Notes
- Tag: `v2.7.0`
- The log stays on the host. It holds image names, Compose paths and command output. Under `sudo`, root's log (`/root/.local/state/dports/`) is used.

## v2.6.0

### Highlights
- Podman, Incus and LXD support next to Docker, in one table with an ENGINE column when more than one engine is in use (JSON gains an `engine` field).
- Incus and LXD: ports come from proxy devices and network-forward rules, mapped to the instance they reach. `-t` resolves tunnel routes to Incus instances, and `-I` shows their details, console log, restart and shell.
- Podman: `dports update` checks images with skopeo (or `podman manifest inspect`) and recreates Compose services (`podman compose up -d --force-recreate`) and systemd-managed containers (Quadlet) by restarting their unit.
- Choose the engines in `~/.config/dports/config` or `/etc/dports.conf` (`engines = docker,incus`), with `DPORTS_ENGINES`, or `--engine`. Without configuration they are auto-detected from their command and socket or storage, without contacting any daemon. `dports engines` shows the result.

### Notes
- Tag: `v2.6.0`
- Incus and LXD need `jq` or `python3` (to read their API). They have no registry images, so `dports update` leaves them out.
- Checked against real Podman 4.9 with podman-compose and Incus 6.0, plus automated tests with fake CLIs. LXD and systemd units are covered by the tests only.
