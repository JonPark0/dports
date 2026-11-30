# dports - working rules

Standing rules for working on this repository. Progress notes and one-off
state belong in HANDOFF.md, not here.

## Repositories and branches

- Primary repository: Forgejo, https://git.palnarium.com/JonPark0/dports.
  Pull requests, releases, the apt repository and CI (Forgejo Actions) all
  live there.
- https://github.com/JonPark0/dports is a push mirror of Forgejo (synced on
  every Forgejo commit and every 8 hours). The mirror overwrites GitHub
  branches with Forgejo's state, so a commit that exists only on GitHub is
  lost at the next sync. After pushing to GitHub, move the branch to Forgejo
  right away (see "Release flow"). If it was overwritten, push the same
  commits to GitHub again as a fast-forward and repeat.
- Cloud sessions push to GitHub (`origin`) only, as a fast-forward. Force
  pushes are not used.
- Work branch: `claude/cool-galileo-jc1f98`. After its pull request is
  merged, restart it from main before new work:
  `git fetch origin main && git checkout -B claude/cool-galileo-jc1f98 origin/main`.

## Release flow (owner and agent)

1. Agent: commit on the work branch, run `make check test`, push to GitHub.
2. Owner (on their PC, PowerShell):
   `git fetch origin`, then
   `git push https://git.palnarium.com/jonpark0/dports.git origin/claude/cool-galileo-jc1f98:refs/heads/claude/cool-galileo-jc1f98`.
   Forgejo HTTPS pushes need an access token as the password (the account
   uses 2FA).
3. Agent: open the pull request through the Forgejo API (base `main`, head
   the work branch); the cloud environment injects the token for
   `git.palnarium.com`:
   `curl -X POST -H 'Content-Type: application/json' --data @pr.json https://git.palnarium.com/api/v1/repos/JonPark0/dports/pulls`
   (build `pr.json` with `jq -n`).
4. Owner: merge the pull request in the Forgejo UI, then
   `git pull https://git.palnarium.com/jonpark0/dports.git main`, check
   `git show HEAD:dports.bash | Select-String '^DPORTS_VERSION='`, and only
   then `git tag vX.Y.Z` and
   `git push https://git.palnarium.com/jonpark0/dports.git vX.Y.Z`.
5. The tag push starts `.forgejo/workflows/release.yml`: it builds the debs
   (all, amd64, arm64, armhf), uploads them to the Forgejo Debian registry
   (`stable/main`) and attaches them to a Forgejo release.
6. Agent: verify the run (`/api/v1/repos/JonPark0/dports/actions/tasks`),
   the release assets, the apt index
   (`/api/packages/jonpark0/debian/dists/stable/main/binary-amd64/Packages`),
   the deb contents (`DPORTS_VERSION`) and the mirror (`/push_mirrors`,
   `last_error` empty).

Never tag before the pull request is merged: CI rewrites the version from
the tag name, so the old code is published under the new number. The apt
upload treats an existing version as success (HTTP 409), so a bad version is
not replaced by re-running; delete the package version and the release in
the Forgejo UI first, then delete and re-push the tag (a tag push starts
the build; the manual "Run workflow" form also works with a `tag` input).
A pull request without a version change (docs, CI, chore) needs no tag.

## Versions and release notes

- The version appears in `dports.bash` (`DPORTS_VERSION` and the header
  comment), `dports.fish`, `dports.zsh`, `install.sh` (`VERSION`) and
  `debian/control`. `make check` fails when fish, zsh or install.sh differ.
- Each release updates `CHANGELOG.md`, `debian/changelog`, `RELEASE.md`
  and, for user-visible behavior, both `README.md` (English, default) and
  `README.ko.md` (Korean).
- Documentation style: plain text, no emoji or decorative characters.

## Code

- `dports.bash` is the only implementation (bash 4.3 or newer).
  `dports.fish` and `dports.zsh` are thin wrappers that run it; the Debian
  package installs it as `/usr/bin/dports`.
- Engines: docker and podman share the CLI code (`_dk` runs
  `$_dports_dk`); incus and lxd are read through `incus query` /
  `lxc query` (jq or python3). Engines come from `/etc/dports.conf`,
  `~/.config/dports/config`, `DPORTS_ENGINES` or `--engine`; auto-detection
  never contacts a daemon.
- Keep work that a feature does not need out of the default path (for
  example the update log adds no command or file access while it is off).
- `dports update` compares RepoDigests with the registry; on the containerd
  image store an image ID is the multi-platform index digest, so compare
  the host platform's manifest (`image inspect --platform P --format
  '{{.Descriptor.Digest}}'`) before calling a container outdated.

## Tests

- `make check test` must pass before every push. Tests use fake CLIs
  (`tests/fake-docker`, the fakes written by `tests/test_engines.sh`) and
  need no Docker.
- Tests pin `DPORTS_ENGINES=docker` (or the engine under test) and point
  `XDG_CONFIG_HOME` / `XDG_STATE_HOME` at temporary directories so the
  real configuration and log are never touched.
- Write the failing test first; extend the fakes to answer exactly what
  the real CLI answers.
- Do not commit generated files (`__pycache__/`, `*.pyc`, `build/`,
  `dist/`, `*.deb`).

## Communication

- Answer the owner in Korean, concise, without filler.
- Commands for the owner go in separate code blocks, one command each;
  the owner uses PowerShell on Windows and bash on the server (YCServer).
