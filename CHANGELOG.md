# Changelog

## v2.7.1

### Bug fixes
- `dports update` kept listing containers as "running an older image than their tag" when only the tag's multi-platform index had changed (another platform or an attestation rebuilt) and the image for this host's platform was the same. On the containerd image store (the default since Docker 29) an image ID is the index digest, so the IDs differed while Compose rightly had nothing to recreate. dports now compares the manifest for this host's platform before calling a container outdated.

## v2.7.0

### New features
- Update log: `dports log on` records every `dports update` run in `~/.local/state/dports/update.log` (`$XDG_STATE_HOME`): the engines and their versions, each image check (local image, digests, the method and what the registry answered), each pull (image before and after, output) and each recreate (command, output, exit status and the check below). `dports log show [N]` prints the last runs, `dports log off` stops recording, `dports log` shows the state. The setting is `log = on` in `/etc/dports.conf` or `~/.config/dports/config`, or `DPORTS_LOG`. A log over 1 MB is moved to `update.log.1`. With logging off nothing is written or run.

### Bug fixes
- A recreate that ends without error but leaves a container on the old image (for example when a different Compose tool creates a new container next to it) is now reported as `failed` instead of `recreated`: after recreating, dports checks the image each container runs.

## v2.6.0

### New features
- Podman, Incus and LXD support next to Docker. All engines in use appear in one table, with an ENGINE column when there is more than one; JSON gains an `engine` field.
- Incus and LXD: ports come from proxy devices (including ranges and stopped instances with `-a`) and from the port forwards of managed networks, mapped to the instance by its address. They are read through the API (`incus query`, needs jq or python3); instance state is only requested when forwards or `-t` need it.
- Podman: listing, `-a`, `dports update` (skopeo, or `podman manifest inspect`), Compose services recreated with `podman compose up -d --force-recreate`, and containers run by systemd (Quadlet, `PODMAN_SYSTEMD_UNIT`) recreated by restarting their unit.
- `-t`: cloudflared may run under Docker or Podman, and its routes resolve to containers of any engine, including Incus instances by address or proxied port.
- `-I`: details, logs (the console log for Incus/LXD), restart and shell for every engine.
- Engine selection: `engines = ...` in `/etc/dports.conf` or `~/.config/dports/config` (also `refresh` and `timeout`), `DPORTS_ENGINES`, or `--engine`. Without it, engines are auto-detected from their command and socket or storage, without contacting any daemon.
- `dports engines` shows what is installed, detected and in use, and where the choice came from.

### Bug fixes
- `dports update` could wait forever when its temporary directory could not be created.

### Changes
- `tests/test_engines.sh` covers Podman, Incus, LXD and engine selection with fake CLIs whose output follows podman 4.9 and incus 6.0.

## v2.5.0

### New features
- `dports update` is one full-screen flow: checking (live status per image), choosing, pulling (live progress per image) and recreating, without dropping back to the shell in between. A summary stays in the terminal when you leave.
- Recreate screen: containers that run an older image than their tag, one row per Compose service. Enter recreates the service under the cursor, Space selects, `s` recreates the selected ones, `A` all of them; the same actions are buttons (Tab, Left/Right, Enter). dports runs `docker compose up -d --no-deps SERVICE` in the project directory. Containers outside Compose are listed as `manual`.
- Outdated containers are found even without pulling (an image pulled earlier but never applied). `r` opens the recreate screen from the image list, and `--check` lists them with the command to run.
- `dports update --recreate` recreates every outdated Compose service without asking (with `--yes`).
- `dports -I` (experimental): browse ports, and tunnel routes with `-t`, in a full-screen view with search (`/`), container details (state, health, Compose project, ports, networks, outdated image), logs (`l`), restart (`R`, asks first), shell (`e`) and refresh every 5 s (`DPORTS_REFRESH`).
- Zsh support: `dports.zsh` and the completion `_dports`; `install.sh --zsh`; the Debian package ships the completion.

### Changes
- Fish and Zsh run `dports.bash`, so every feature exists once. The Fish function is a few lines; the Debian package no longer ships it (Fish uses `/usr/bin/dports` with its completions).
- The installer keeps `~/.local/share/dports/dports.bash` while Fish or Zsh still uses it.
- `make test` also drives the full-screen views, the Zsh and Fish front ends and Zsh completion in a pseudo-terminal (`tests/test_tui.py`, Python standard library only); CI installs python3, zsh and fish to run them.

## v2.4.3

### Bug fixes
- The `dports update` report wrapped long CONTAINERS lists onto the next line. On a terminal the column now fits the width and ends with "+N more" for the containers that did not fit; in a pipe or file every container is still listed. The full-screen checklist shows the complete list in its "Used by" line.

## v2.4.2

### Bug fixes
- The `dports update` report (shown with `--check`, without a terminal, or when everything is up to date) capped the IMAGE column at 50 characters, so longer names pushed their STATUS out of line. The column now fits the longest name. The full-screen checklist still shortens long names and shows the full name in the line under the list.

## v2.4.1

### Bug fixes
- `dports update` showed locally built images as `unknown` on the containerd image store (the Docker Engine 29+ default), where they also have a registry digest. Images that their registry does not have (for example a bare name like `myapp` that is not on Docker Hub) are now `local`.
- The reason under the checklist now says why a registry query failed: Docker Hub rate limit, login needed (with the registry name), registry unreachable, or no answer within `DPORTS_TIMEOUT`.

## v2.4.0

### New features
- `dports update` has its own full-screen checklist instead of whiptail/dialog. It shows the containers that use each image and why a status is unknown, scrolls, follows terminal resizes, and has keys to select images with updates, all or none.
- New `local` status for locally built images, separate from `unknown`. Only images with an update are selected by default.
- `dports update --check` (report only) and `--yes` (pull every update). Without a terminal, `update` only reports.
- After pulling, dports prints the `docker compose up -d` command that recreates the affected containers.
- Live progress while checking; at most 8 registry queries at a time, each limited to 30 s (`DPORTS_TIMEOUT`).
- Installer: `uninstall --apt` / `--no-apt` to decide about the Debian package explicitly.

### Bug fixes
- 32-bit ARM hosts without buildx compared against the wrong arm variant and always reported an update.
- `dports update` ignored `-C/--no-color` and every option given after `update`.
- `dports -t` printed a bogus `*  ()` row, and skipped the tunnel's config file, when cloudflared's metrics server answered without any ingress rule.
- `install.sh uninstall` removed the system-wide Debian package with sudo even when only one shell was selected; it now asks first (or follows `--apt` / `--no-apt`).
- The installer downloaded files from the `main` branch instead of the release it belongs to, and, when piped to bash, used files from the current directory.
- `make deb` failed with "control directory has bad permissions 777" under umask 000, as in some CI containers.

### Changes
- Fish runs `dports update` from `dports.bash`, so there is one implementation; the installer keeps a copy in `~/.local/share/dports/`.
- `dports` no longer runs `docker info` before every listing; the `docker ps` call reports an unreachable daemon.
- Debian package: needs Bash 4.3+, no longer recommends whiptail, and lists Docker under Suggests instead of Depends (apt installed docker.io on hosts whose Docker came from snap or static binaries). The empty maintainer scripts are gone.
- `make test` runs the update tests against a fake docker CLI; the release workflow runs them too.
- Documentation rewritten without emoji; this changelog moved out of the README.

## v2.3.0

### New features
- `-t/--tunnel`: list Cloudflare Tunnel hostnames and the containers they route to, read from cloudflared's metrics server (including dashboard-managed tunnels) or its config file

### Bug fixes
- `dports update` reported every image as outdated on the containerd image store (the Docker Engine 29+ default); updates are now detected from `RepoDigests` and work on both image stores
- `dports update` no longer lists containers still running an old image as bare image IDs, skips digest-pinned images, and no longer prints job-control noise (`[1] 1234`) when run as a shell function
- Removed `eval` of dialog output and the traps that overwrote the calling shell's own traps
- Fish: update checks now really run in parallel, and completions are shipped separately so they work before the first `dports` run
- `-a/--all` now shows the port bindings of stopped containers (they were never displayed)
- Installer: `--help` printed raw escape codes; the dialog UI reported success even when the download failed; uninstall deleted any file in `~/.bash_functions` that merely mentioned "dports"; `--yes` was ignored
- Debian package: `fish` moved from Recommends to Suggests (apt no longer installs fish by default)

## v2.2.2

- `dports update` checks images in parallel

## v2.2.1

- Fixed the `docker manifest inspect` reference syntax

## v2.2.0

### New features
- `dports update` subcommand with a whiptail/dialog checklist for pulling image updates

## v2.1.4

### CI/CD
- Release workflow treats already-published packages (HTTP 409) as success and no longer fails when a release does not exist yet (HTTP 404)

## v2.1.3

### Bug fixes
- Build and publish Debian packages for `all`, `amd64`, `arm64`, and `armhf`
- Make apt repository examples use host architecture (`dpkg --print-architecture`)
- Add troubleshooting guidance for apt architecture index notices

## v2.1.2

### CI/CD
- Added GitHub Actions release workflow (mirrors Forgejo Actions)

## v2.1.1

### Bug fixes
- Fixed version mismatch in `dports.fish` (was reporting `2.0.0`)
- Fixed undefined `UNCHECK` symbol in installer shell detection display
- Fixed temp file leak in installer when interrupted (Ctrl+C / signal)
- Fixed JSON output comma placement (commas now correctly trail each object)

## v2.1.0

### New features
- Debian package support: install via `apt` from the Forgejo package registry
- Forgejo Actions CI/CD workflow for automated `.deb` builds on tag push
- Makefile for local `.deb` package builds (`make deb`)
- Fish function installed system-wide via `/usr/share/fish/vendor_functions.d/`

## v2.0.0

### New features
- Interactive TUI installer using whiptail/dialog
- Automatic shell detection (Bash, Fish)
- Installation progress dialogs
- Automatic shell session activation after install
- Filtering options (`-p`, `-n`, `-i`)
- JSON output (`-j`)
- Quiet mode (`-q`)
- Verbose mode showing internal ports (`-v`)
- Color control (`-c`, `-C`)
- Support for stopped containers (`-a`)

### Improvements
- Fish shell tab completions
- Improved error handling and messages
- Fixed IPv6 address parsing
- Fallback to simple text menu when whiptail unavailable

## v1.0.0

- Initial release
- Basic port listing functionality
