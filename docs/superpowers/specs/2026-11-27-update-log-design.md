# dports update log (v2.7.0) - design

## Why

`dports update` sometimes reports the same update again on the next run: the
image is still `update`, or a container still runs an older image than its tag
after it was "recreated". The cause cannot be seen today: dports keeps only the
last line of a failed command and nothing of a successful one. The user wants to
leave a log switched on until the problem happens again and read it afterwards.

## Goals

- `log = on|off` setting, switched with `dports log on` / `dports log off`.
- While on, every `dports update` run appends what it did to a log file; the
  screen output does not change.
- After a recreate, check that the containers really run the new image, and
  report `failed` when they do not (always, logging on or off).

## Non-goals

- Logging the port listing, `-I`, `-t` or `dports engines`.
- A `--debug` flag that prints to the screen (option 2, not chosen).
- Sending logs anywhere: the file stays on the host.

## Anti-goals

- Any cost while logging is off (no extra commands, no file access).
- Unbounded log growth.

## Approaches

- **A. Setting + `dports log` subcommand (chosen).** Same config files as
  `engines`, `refresh`, `timeout`; one command to switch; `DPORTS_LOG` overrides.
- B. Setting only: switching means editing the file by hand.
- C. Marker file in the state directory: separate from the config files, and no
  system-wide setting.

## Design

**Setting.** Key `log` in `/etc/dports.conf` and `~/.config/dports/config`
(user file wins); `DPORTS_LOG` in the environment wins over both. Accepted:
on/off, true/false, yes/no, 1/0. Default off.

**Subcommand.** `dports log` with:
- (none) or `status`: on/off, where it was set, the log path and its size.
- `on` / `off`: write `log=on|off` into the user config file (replace an
  existing `log=` line, else append; create the file and directory). Warn when
  `DPORTS_LOG` would override it.
- `show [N]`: print the last N runs (default 1).
- `path`: print the log path.

**File.** `${XDG_STATE_HOME:-~/.local/state}/dports/update.log`. Before a run,
a file over 1 MB is moved to `update.log.1` (one old file kept). If the file
cannot be written, warn once on stderr and run without the log.

**What a run records** (each record written with one append, so the parallel
checks do not interleave):
- Header: time, dports version, arguments, engines, platform, engine server
  version and `compose version`.
- Each image check: image, engine, local image ID, RepoDigests, method
  (buildx / manifest / skopeo / podman manifest), remote digest(s), result and
  the registry error text when there is one.
- Each pull: image ID before and after, exit status, last 20 output lines.
- Each recreate: directory, full command, exit status, full output, then the
  verification (container, image ID it runs, image ID of its tag).
- Footer: end time and exit status.

**Recreate verification.** After `compose up` (or `systemctl restart`)
succeeds, look up the item's containers again (Compose: by project + service
labels; systemd: by container name) and compare each `.Image` with the current
ID of the tag. A mismatch makes the item `failed` with "still runs the old
image after recreating". Used by the text flow and the full-screen flow.

**Packaging and docs.** Version 2.7.0; help text, completions (bash help, zsh,
fish), README (en/ko) section, CHANGELOG, debian/changelog, RELEASE.md.

**Tests.** `tests/test_update.sh` with the fake docker: log off writes nothing;
`log on/off` edits the user config; a run with log on writes header, checks,
pulls, recreates; `show` prints the last run; rotation over 1 MB; fake compose
that does not recreate is reported `failed`. The fake compose is changed to
record that it recreated a service so the verification passes otherwise.

## Left to the builder

Exact wording of messages and the log record layout.
