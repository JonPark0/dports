<p align="center"><img src="docs/images/banner.png" alt="dports: Docker ports, Cloudflare Tunnel routes and image updates in one terminal command" width="100%"></p>

**English** | [한국어](README.ko.md)

# dports

Container port mappings, Cloudflare Tunnel routes and image updates, in one terminal command. Works with Docker, Podman, Incus and LXD.

## About

dports is a small command-line tool for people who run containers on their own servers: a home lab, a VPS, a Raspberry Pi. It answers three everyday questions without a web UI or an agent:

- **Which container is on which port?** `docker ps` packs every port mapping of a container into one wide column, and Incus keeps its ports in proxy devices and network forwards. dports prints one row per published port across Docker, Podman, Incus and LXD, sorted, with filters by port, name and image, and as JSON or a plain port list for scripts.
- **What is behind each tunnel hostname?** Services published through Cloudflare Tunnel have no host port, so they never show up in a port list. dports reads cloudflared's ingress rules and matches every hostname to the container that serves it.
- **Are my images up to date?** `dports update` compares each running container's image with its registry, pulls the ones you pick and recreates the Compose services that use them, all in one full-screen flow. It also finds containers still running an older image after an earlier pull.

How it is built:

- **One Bash script, nothing to run in the background.** dports only calls the engines' own CLIs (`docker`, `podman`, `incus`, `lxc`). It installs no agent, opens no port and starts no container, and it only talks to the engines that are actually in use.
- **Read-only unless you ask.** Listing never changes anything. Pulling, recreating and restarting happen only after you choose them.
- **Works where you work.** Bash, Fish and Zsh share one implementation, with tab completion in Fish and Zsh. It runs over SSH, on amd64, arm64 and armhf, and on both the classic and the containerd image store.

## Features

- Port table for running (or all) containers, with optional internal ports
- Docker, Podman, Incus and LXD, one table for all of them; auto-detected or chosen in a config file
- Filters by port, container name and image name; JSON and plain output for scripts
- `dports -t`: Cloudflare Tunnel hostnames and the containers behind them
- `dports update`: check, pull and recreate in one full-screen flow, or `--check` / `--yes --recreate` without it
- `dports log on`: a log of what each update checked, pulled and recreated, to find out why an update keeps coming back
- `dports -I` (experimental): browse ports and tunnel routes with search, details, logs, restart and a shell

<p align="center"><img src="docs/images/ports.png" alt="dports -t: port table and Cloudflare Tunnel routes" width="88%"></p>

## Quick start

```bash
dports                  # published ports of running containers
dports -t               # ... and the hostnames served through Cloudflare Tunnel
dports update           # check images, pull updates, recreate containers
dports -I -t            # browse everything in a full-screen view (experimental)
dports engines          # which container engines are installed and in use
```

## Installation

### APT package (Debian/Ubuntu, recommended)

```bash
# 1. Add the repository key
curl -sS "https://git.palnarium.com/api/packages/jonpark0/debian/repository.key" \
  | gpg --dearmor \
  | sudo tee /usr/share/keyrings/forgejo-dports.gpg > /dev/null

# 2. Add the repository
ARCH="$(dpkg --print-architecture)"
echo "deb [arch=${ARCH} signed-by=/usr/share/keyrings/forgejo-dports.gpg] https://git.palnarium.com/api/packages/jonpark0/debian stable main" \
  | sudo tee /etc/apt/sources.list.d/dports.list

# 3. Install
sudo apt update && sudo apt install dports
```

This installs `/usr/bin/dports` for every user, plus Fish and Zsh completions. Upgrade with `sudo apt upgrade dports`, remove with `sudo apt remove dports`.

### Installer script (per user)

```bash
bash <(curl -fsSL https://git.palnarium.com/jonpark0/dports/raw/branch/main/install.sh)
```

The installer detects Bash, Fish and Zsh, lets you choose which to set up (whiptail/dialog checklist, or a text menu), and downloads the files of the matching release tag.

| Command | Effect |
|---------|--------|
| `install.sh --all` | Install for every detected shell without asking |
| `install.sh --bash` / `--fish` / `--zsh` | Install for one shell only |
| `install.sh --simple` | Use the text menu instead of whiptail/dialog |
| `install.sh uninstall --all` | Remove the per-user installation |
| `install.sh uninstall --apt` | Also remove the Debian package (otherwise you are asked first) |

Files installed:

- Bash: `~/.bash_functions/dports`, loaded from `~/.bashrc`
- Fish: `~/.config/fish/functions/dports.fish`, `~/.config/fish/completions/dports.fish`, and `~/.local/share/dports/dports.bash`
- Zsh: `~/.local/share/dports/dports.zsh` (loaded from `~/.zshrc`), `~/.local/share/dports/zsh/_dports`, and `~/.local/share/dports/dports.bash`

### Manual installation

Bash:

```bash
mkdir -p ~/.bash_functions
cp dports.bash ~/.bash_functions/dports
# then add to ~/.bashrc:
for f in ~/.bash_functions/*; do [ -f "$f" ] && . "$f"; done
```

Fish:

```fish
cp dports.fish ~/.config/fish/functions/
cp completions/dports.fish ~/.config/fish/completions/
```

Zsh (in `~/.zshrc`):

```zsh
source /path/to/dports/dports.zsh   # also loads completions/_dports next to it
```

The Fish and Zsh functions look for `dports.bash` in `$DPORTS_BASH`, `~/.local/share/dports/`, next to themselves, and as the `dports` command (Debian package). Check the installation with `dports --version`.

## Usage

```
dports [OPTIONS]
dports -I [-t] [-a] [FILTERS]
dports update [--check | --yes] [--recreate]
dports engines
dports log [on | off | status | show [N] | path]
```

| Option | Description |
|--------|-------------|
| `-v`, `--verbose` | Also show the internal (container) port |
| `-a`, `--all` | Include stopped containers |
| `-p`, `--port PORT` | Only this host port (exact match) |
| `-n`, `--name NAME` | Container name contains NAME (case-insensitive) |
| `-i`, `--image IMAGE` | Image name contains IMAGE (case-insensitive) |
| `-t`, `--tunnel` | Also show Cloudflare Tunnel routes |
| `-c`, `--color` / `-C`, `--no-color` | Force or disable colors |
| `-q`, `--quiet` | Print host ports only, one per line |
| `-j`, `--json` | Print JSON |
| `-I`, `--interactive` | Browse in a full-screen view (experimental) |
| `--engine LIST` | Engines for this run: `docker`, `podman`, `incus`, `lxd`, `auto` (comma-separated) |
| `-h`, `--help` / `-V`, `--version` | Help / version |

Filters can be combined; all of them must match.

```bash
dports -v                       # with the internal port (80 -> 8080/tcp)
dports -p 8080                  # who uses host port 8080
dports -n web -i nginx          # name contains "web" and image contains "nginx"
dports -a                       # include stopped containers (their configured bindings)
dports -q | grep -qx 8080 && echo "8080 is taken"
dports -j | jq '.[] | select(.port == "80")'
dports -c | less -R             # keep colors in a pager
```

JSON output is an array of `{"port", "name", "internal", "image", "engine"}` objects.

## Container engines

dports works with **Docker**, **Podman**, **Incus** and **LXD**. When more than one is in use, the tables get an `ENGINE` column.

| Engine | Ports | `-t` targets | `dports update` | Recreate after a pull |
|--------|-------|--------------|-----------------|-----------------------|
| Docker | published ports | yes | yes (buildx, or `docker manifest`) | `docker compose up -d` |
| Podman | published ports | yes | yes (skopeo, or `podman manifest`) | `podman compose up -d --force-recreate`; systemd units (Quadlet) with `systemctl restart` |
| Incus, LXD | proxy devices and network forwards | yes (by address or proxied port) | not applicable | not applicable |

Incus and LXD instances are not created from registry images, so `dports update` leaves them out. `-I` works for all engines: logs are the instance's console log, the shell is `incus exec`.

**Choosing engines.** Without configuration dports uses every engine that looks present. It only checks that the command exists and that the engine's socket or storage is on disk, without contacting any daemon, and it queries only the engines in use. To choose them, write a config file:

```ini
# ~/.config/dports/config  (or /etc/dports.conf for all users)
engines = docker,incus     # docker, podman, incus, lxd, auto (comma-separated)
refresh = 5                # dports -I refresh interval in seconds, 0 = off
timeout = 30               # registry query limit in seconds
```

`DPORTS_ENGINES=podman dports` or `dports --engine podman` override it for one run. `dports engines` shows what is installed, what was detected, what is in use and where that choice came from:

```
$ dports engines
ENGINE    INSTALLED  DETECTED  ACTIVE  COMMAND
docker    yes        yes       yes     docker
podman    yes        no        no      podman
incus     yes        yes       yes     incus
lxd       no         no        no      lxc
```

Incus and LXD are read through their API (`incus query`), which needs `jq` or `python3`. Instance state (addresses) is only requested when network forwards or `-t` need it.

## Cloudflare Tunnel routes

Containers published through [Cloudflare Tunnel](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/) have no host port, so the port table cannot show them. `-t` adds a table that maps each tunnel hostname to the container behind it (see the screenshot above).

- `-v` shows the full service URL and the cloudflared container instead of `TARGET`.
- `-t -j` and `-t -q` print only the tunnel routes (JSON with `hostname`, `path`, `name`, `image`, `port`, `protocol`, `service`, `tunnel`; or one hostname per line).
- `-n`, `-i` and `-p` filter by the target container's name, image and port.
- A name in parentheses is a target that is not a local container. A hostname of `*` is a catch-all rule, or a quick tunnel whose hostname is unknown.

dports finds running `cloudflared` containers and reads their ingress rules from, in order:

1. The metrics server (`/config` on ports 20241-20245, or `--metrics` / `TUNNEL_METRICS`). This also covers dashboard-managed (token) tunnels, but needs a native Linux Docker host (not Docker Desktop, rootless Docker or a remote daemon) and `curl` or `wget`.
2. The config file inside the container (`--config`, or `/etc/cloudflared/config.yml` and the other default locations), read with `docker cp`.
3. A `--url` / `TUNNEL_URL` origin (quick tunnels).

A rule's service (for example `http://web:8080`) is matched to a container by name, Compose service, network alias, hostname or IP on a network shared with cloudflared. `localhost` means the container that shares cloudflared's network namespace, or a published port when cloudflared uses host networking; `host.docker.internal` means a published port.

## Image updates

`dports update` runs as one full-screen flow, from checking to recreating, and leaves a summary in the terminal when you exit.

**1. Checking.** Every running container's image is compared with its registry, in parallel, with live status per image.

<p align="center"><img src="docs/images/update-check.png" alt="dports update: checking the registries" width="80%"></p>

**2. Choosing.** Only images that have an update are selected at first. The lines under the list explain the status of the image under the cursor.

<p align="center"><img src="docs/images/update.png" alt="dports update: choosing images to pull" width="80%"></p>

**3. Pulling.** The selected images are pulled one by one, each row showing its progress and result.

**4. Recreating.** Containers that now run an older image than their tag (because of this pull, or an earlier one) are listed per Compose service, and dports runs `docker compose up -d --no-deps SERVICE` in the project's directory.

<p align="center"><img src="docs/images/recreate.png" alt="dports update: recreating Compose services" width="80%"></p>

| Screen | Keys |
|--------|------|
| Images | Up/Down, `k`/`j` move (PgUp/PgDn, Home/End jump); Space selects; `u`, `a`, `n` select updates, all, none; Enter pulls; `r` opens the recreate screen without pulling; `q` quits |
| Recreate | Enter recreates the service under the cursor; Space selects; `s` recreates the selected ones; `A` recreates all; Tab moves to the buttons (Left/Right, Enter); `q` is done |

Containers that are not managed by Docker Compose show as `manual`: dports cannot know their `docker run` options, so recreate them yourself.

| Status | Meaning |
|--------|---------|
| `update` | The registry has a newer image for the tag (selected by default) |
| `current` | The local image matches the registry |
| `pinned` | Referenced by digest, so pulling cannot change it |
| `local` | Built locally or loaded from a file: no registry digest, or the registry does not have the image |
| `unknown` | The registry could not be asked or gave no clear answer; the line under the list says why |

Without the full-screen view:

```bash
dports update --check              # only report; also what happens without a terminal
dports update --yes                # pull every image that has an update
dports update --yes --recreate     # ... and recreate every outdated Compose service
```

Updates are detected by comparing the digest recorded when the image was pulled (`RepoDigests`) with the registry, which works with both the classic and the containerd image store. `docker buildx` is used when available, otherwise `docker manifest inspect` parsed with `jq` or `python3`. At most 8 registries are queried at a time, each with a 30 second limit (`DPORTS_TIMEOUT`).

## Update log

When `dports update` keeps offering the same update, or a container still runs an old image after it was recreated, turn on the update log and look at the run where it happened:

```bash
dports log on          # record every dports update run
dports log show        # the last run (dports log show 3: the last three)
dports log             # on or off, where it was set, the log file and its size
dports log off
```

The log is `~/.local/state/dports/update.log` (`$XDG_STATE_HOME`). For each run it records the engines and their versions; for each image the local image ID, its recorded digests, how the registry was asked (buildx, manifest, skopeo) and its answer or error; for each pull the image ID before and after and the output; for each recreate the directory, the command, its output and exit status, and which image every container runs afterwards. A log over 1 MB is moved to `update.log.1`.

The setting is `log = on` (or `off`) in `~/.config/dports/config` or `/etc/dports.conf`; `DPORTS_LOG=on` overrides it for one run. It is off by default, and while it is off nothing is written. The log stays on the host but contains image names, project paths and command output. Under `sudo`, root's log is used.

## Interactive browser (experimental)

`dports -I` shows the port table (and tunnel routes with `-t`) in a full-screen view. `-a`, `-p`, `-n` and `-i` work as usual.

<p align="center"><img src="docs/images/browse.png" alt="dports -I -t: interactive browser" width="80%"></p>

| Key | Action |
|-----|--------|
| `/` | Search: rows are filtered as you type; Enter keeps the filter, Esc clears it |
| `l` | Logs of the container (last 500 lines, follows new output; `f` toggles follow) |
| `R` | Restart the container (asks first) |
| `e` | Open a shell in the container (bash, or sh); exit it to come back |
| `r` | Refresh now; the list also refreshes every 5 seconds (`DPORTS_REFRESH`, 0 turns it off) |
| `q`, Esc | Quit |

The detail lines show the container's state, health, Compose project, all its ports and networks, and whether it runs an older image than its tag.

## Requirements

- Docker, Podman, Incus or LXD, with access to it
- Bash 4.3+ (Fish 3.0+ and Zsh 5+ front ends run it)
- `awk`, `sort`, `uniq`
- For `-t`: `curl` or `wget` to reach cloudflared's metrics server
- For `dports update`: `docker buildx` (recommended), or `jq` / `python3`; Docker Compose v2 (`docker compose`) to recreate services. With Podman: `skopeo` (recommended) and `podman compose`
- For Incus and LXD: `jq` or `python3`
- For the installer: `curl` or `wget`; `whiptail` or `dialog` for its menus (optional)

## Troubleshooting

**"Cannot connect to Docker daemon"**: start Docker (`sudo systemctl start docker`) or give your user access (`sudo usermod -aG docker $USER`, then log in again).

**apt prints "Skipping acquire of configured file ... binary-armhf"**: recreate the source line with `[arch=$(dpkg --print-architecture)]` as shown in the installation steps, then run `sudo apt update`.

**"command not found: dports" after the installer**: run `source ~/.bashrc` (Bash), `source ~/.zshrc` (Zsh), or open a new terminal. `type dports` (Bash, Zsh) or `functions dports` (Fish) shows whether it is loaded.

**No tab completion in Zsh**: completion needs `compinit` in `~/.zshrc` (most frameworks such as Oh My Zsh run it for you): `autoload -Uz compinit && compinit`.

**`dports -t` cannot read the ingress rules**: there is no config file in the container and the metrics server is not reachable. This is expected for token tunnels on Docker Desktop, rootless Docker or a remote daemon. On native Linux, install `curl` or `wget` and make sure `--metrics` is not bound to `localhost`.

**`dports update` shows `unknown`**: the line under the checklist gives the reason. Usually a private registry without `docker login <registry>`, the Docker Hub rate limit for anonymous requests (`docker login` raises it), or a multi-platform image on the containerd store without `docker buildx`.

**An engine is missing from the table, or one shows up that you do not use**: `dports engines` shows what was detected and why. Choose explicitly with `engines = ...` in `~/.config/dports/config`. For Incus, your user needs access to the daemon (the `incus-admin` group, or `incus-user` for a per-user project).

**`dports update` offers the same update again, or a recreated container still runs the old image**: turn on the [update log](#update-log) (`dports log on`), run the update again, and read `dports log show`. A recreate that left a container on the old image is reported as `failed` with the container's name.

**Recreating a service fails with "The Compose project directory is not on this host"**: the container was started from another machine or a path that no longer exists (for example through a remote Docker context). Run `docker compose up -d` where the project lives.

## Development

```bash
make check   # syntax checks (bash; fish, zsh, shellcheck when installed), version consistency
make test    # tests against a fake docker CLI: update logic (bash), full-screen views and
             # shell front ends in a pseudo-terminal (python3, zsh, fish when installed)
make deb     # build dports_<version>_all.deb
make screenshots   # re-render the images in docs/images (needs pyte, playwright)
```

The screenshots are rendered from the real dports output against `docs/tools/demo-docker`, a stand-in for the docker CLI with sample containers.

Pushing a `vX.Y.Z` tag runs the Forgejo release workflow: it builds the packages, uploads them to the apt repository and creates the release. Changes are listed in [CHANGELOG.md](CHANGELOG.md).

## License

MIT, see [LICENSE](LICENSE).

Author: yeochoon ([Forgejo](https://git.palnarium.com/JonPark0))
