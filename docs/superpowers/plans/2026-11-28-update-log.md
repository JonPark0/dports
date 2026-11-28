# dports update log Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A `log = on|off` setting with a `dports log` subcommand that records what `dports update` did, plus a check that a recreate really moved containers to the new image.

**Architecture:** All code stays in `dports.bash` next to the existing config and update code. One global, `_dports_log_file`, is empty unless logging is on for this run; every log call is a no-op on an empty value, so a run with logging off does nothing extra. Tests extend `tests/test_update.sh` and `tests/fake-docker`.

**Tech Stack:** bash 4.3+, coreutils, awk (already required). No new dependencies.

**Spec:** `docs/superpowers/specs/2026-11-27-update-log-design.md`

## Global Constraints

- Logging off (the default) adds no command and no file access to any run.
- Log path: `${XDG_STATE_HOME:-$HOME/.local/state}/dports/update.log`; over 1 MB (1048576 bytes) before a run it becomes `update.log.1` (one old file kept).
- Setting precedence: `DPORTS_LOG` > `~/.config/dports/config` (`$XDG_CONFIG_HOME`) > `/etc/dports.conf`. Values on/off, true/false, yes/no, 1/0 (any case).
- Screen output of `dports update` does not change, except recreates that did not take now show `failed`.
- Only `dports update` writes the log.
- Version 2.7.0 in every place that carries 2.6.0 today.

## Review Focus

- State directory cannot be created or written (file in its place, read-only home): one warning on stderr, the update runs normally. Test in Task 2.
- Eight parallel image checks writing at once: every check record is whole and none is mixed with another. Test in Task 2.
- `dports log on` on a config file that already has `log = off   # comment` or `engines=` lines: the log line is replaced once, other lines untouched. Test in Task 1.
- `dports log show` before any run: a clear "no log yet" message and exit 0. Test in Task 1.
- Compose returns 0 but the container still runs the old image: reported `failed` in both the text flow and the full-screen flow, never `recreated`. Test (text flow) in Task 3.

---

### Task 1: `log` setting and `dports log` subcommand

**Files:**
- Modify: `dports.bash` (`_dports_config_load` ~309, main dispatch ~2612, `_dports_usage` ~51)
- Modify: `completions/_dports`, `completions/dports.fish`
- Test: `tests/test_update.sh` (new section "dports log")

**Interfaces:**
- Produces: `cfg_log` ("on" | "off" | "" when unset), `cfg_log_src` (file path, or `DPORTS_LOG`), `cfg_log_bad` (raw value when invalid, else ""), set by `_dports_config_load`.
- Produces: `_dports_log_path` - prints the log path.
- Produces: `_dports_log_enabled` - returns 0 when `cfg_log == on` (call after `_dports_config_load`).
- Produces: `_dports_log_cmd ARGS...` - the subcommand: `""|status`, `on`, `off`, `path`, `show [N]`; unknown argument prints an error and returns 1.
- Run separator line in the log file (Task 2 writes it, `show` splits on it): a line starting with `=== dports update `.

- [ ] **Step 1: Write the failing tests** (all with `XDG_CONFIG_HOME=$work/cfg XDG_STATE_HOME=$work/st`, `DPORTS_LOG` unset)
  - `log status off by default`: `dports log` output matches `^Logging: off`.
  - `log on writes the user config`: after `dports log on`, `$work/cfg/dports/config` contains exactly one line matching `^log=on$`; `dports log` matches `^Logging: on \(set in .*/cfg/dports/config\)`.
  - `log on replaces an existing line`: config pre-filled with `engines=docker` and `log = off   # old`; after `dports log on` the file is `engines=docker` + `log=on` (grep -c '^ *log' = 1).
  - `log off`: after `dports log off`, status matches `^Logging: off`.
  - `DPORTS_LOG wins`: `DPORTS_LOG=on dports log` matches `set in DPORTS_LOG`; `DPORTS_LOG=on dports log off` output matches `DPORTS_LOG`.
  - `invalid value is off`: config `log=maybe` -> status matches `^Logging: off` and `invalid value 'maybe'`.
  - `log path`: output equals `$work/st/dports/update.log`.
  - `show before any run`: output matches `No log yet` and exit status 0.
  - `show N`: write a file with three runs (`=== dports update A ===`, `=== dports update B ===`, `=== dports update C ===`, each followed by one line); `show` prints only the C run; `show 2` prints B and C and not A.
  - `unknown log argument`: `dports log bogus` matches `Unknown log option: bogus`, exit 1.

- [ ] **Step 2: Run** `bash tests/test_update.sh` - Expected: the new tests FAIL (`Unexpected argument: log`).

- [ ] **Step 3: Implement** in `dports.bash`: key `log` in the config loop (normalize with a case on the lower-cased value; invalid -> `cfg_log=off`, `cfg_log_bad=value`), `DPORTS_LOG` override after the loop; `_dports_log_path`; `_dports_log_enabled`; `_dports_log_cmd` (status shows `Logging: on|off (set in SRC)` or `(default)`, then `Log file: PATH (SIZE)` or `(none yet)`; `on|off` rewrites the user file with awk/temp file + mv, appends when no `log` line, creates the directory; `show` uses awk to print the last N runs split on the separator); dispatch `log) shift; _dports_log_cmd "$@"; return $?`. Help text: one `log` line under the subcommands. Completions: `log` subcommand with `on off status show path`.

- [ ] **Step 4: Run** `bash tests/test_update.sh` - Expected: all PASS.

- [ ] **Step 5: Commit** `feat: log setting and dports log subcommand`

### Task 2: Writing the update log (header, checks, pulls)

**Files:**
- Modify: `dports.bash` (`_dports_update` ~1500, `_dports_check_image_update` ~630, `_dports_check_podman` ~743, `_dports_check_start` ~863, `_dports_pull_one` ~1068, TUI pull subshell ~1357)
- Modify: `tests/fake-docker` (`version --format` -> `27.3.1`; `compose version` -> `2.29.7`)
- Test: `tests/test_update.sh`

**Interfaces:**
- Consumes: `_dports_log_enabled`, `_dports_log_path` (Task 1).
- Produces: `_dports_log_file` (global; empty = off), `_dports_log_start ARGS...` (rotation, directory, writability check, header; warns `Note: cannot write the log PATH; continuing without it.` and leaves `_dports_log_file` empty on failure), `_dports_log TEXT` (appends TEXT plus newline with one `printf >>`; no-op when off), `_dports_log_end STATUS`.
- Produces: check globals set (not `local`) by `_dports_check_image_update` / `_dports_check_podman` on every path: `_dl_local_id`, `_dl_digests`, `_dl_method` (buildx | manifest | skopeo | podman-manifest | none), `_dl_remote`, `_dl_errs`.
- Record layout: a first line `[check] IMAGE (ENGINE)`, `[pull] IMAGE (ENGINE)`, `[recreate] LABEL (ENGINE)`, then lines indented two spaces as `key: value`; multi-line output indented four spaces.

- [ ] **Step 1: Write the failing tests**
  - `log off writes nothing`: `update --check` with logging off -> `$work/st/dports` does not exist.
  - `header`: `DPORTS_LOG=on update --yes` -> log has one `^=== dports update ` line, and lines matching `version: 2.7.0`, `args: --yes`, `engines: docker`, `platform: linux/amd64`, `server: 27.3.1`, `compose: 2.29.7`, and a final `^=== end status ` line.
  - `checks are whole`: same run -> `grep -c '^\[check\]'` equals 10 and `grep -c '^  result:'` equals 10; the `nginx:latest` record contains `method: buildx`, `remote: sha256:nginxIDX2`, `result: update`.
  - `registry error is kept`: the `registry.example.com/team/api:1` record contains `401 Unauthorized`.
  - `pull record`: `[pull] nginx:latest` record has `before: sha256:nginxOLD`, `after: sha256:nginxNEW`, `exit: 0`.
  - `rotation`: pre-create a 1100000-byte `update.log` -> after a run `update.log.1` has that size and `update.log` starts with `=== dports update`.
  - `unwritable state dir`: `XDG_STATE_HOME` points at a regular file -> output contains `cannot write the log`, report still printed.

- [ ] **Step 2: Run** `bash tests/test_update.sh` - Expected: new tests FAIL.

- [ ] **Step 3: Implement.** In `_dports_update`, after `_dports_config_load`: `_dports_log_enabled && _dports_log_start "$@"`; log the engines and platform once resolved (server version via `_dk version --format '{{.Server.Version}}'`, compose via `_dk compose version --short`, both only when logging is on); call `_dports_log_end` on every return after the start (use a wrapper: rename the body to `_dports_update_run`, `_dports_update` starts the log, runs it, ends the log with its status). In the check worker in `_dports_check_start`, after the check writes its result, build the whole record in a variable and `_dports_log` it once. Pull: log before/after/exit and `tail -n 20` of the output in `_dports_pull_one` and the TUI pull subshell.

- [ ] **Step 4: Run** `bash tests/test_update.sh` and `bash tests/test_engines.sh` - Expected: all PASS.

- [ ] **Step 5: Commit** `feat: record dports update runs in the update log`

### Task 3: Recreate logging and verification

**Files:**
- Modify: `dports.bash` (`_dports_compose_up` ~974; text recreate ~1681 and TUI ~1392 only if their messages need it)
- Modify: `tests/fake-docker` (`FAKE_COMPOSE_NOOP=1`: record the call but do not mark the service recreated; `inspect --format '{{.Image}}'` prints the running image)
- Test: `tests/test_update.sh`, `tests/test_engines.sh` (podman recreate still passes)

**Interfaces:**
- Consumes: `_dports_log` (Task 2), `r_names`, `r_image`, `r_eng`, `r_kind` (existing `_dports_outdated`).
- Produces: `_dports_verify_recreate K` - returns 0 when every container in `r_names[K]` (comma-separated) runs the current ID of `r_image[K]`; otherwise prints `NAME still runs the old image after recreating` (or `NAME was not found after recreating`) and returns 1. `_dports_compose_up` calls it after a successful command, so both flows get it.

- [ ] **Step 1: Write the failing tests**
  - `no-op compose is failed`: `FAKE_COMPOSE_NOOP=1 update --yes --recreate` -> output matches `site/proxy +failed` and `still runs the old image`; does not match `site/proxy +recreated`; the hint `cd .*/site && docker compose up -d proxy web` is still printed.
  - `recreate record`: `DPORTS_LOG=on update --yes --recreate` -> log has `[recreate] site/proxy (docker)` with `dir:`, `command: docker compose -p site -f .*compose.yaml up -d --no-deps proxy`, `exit: 0`, the compose output line `Container site-proxy-1  Recreated`, and `verify: proxy sha256:nginxNEW (tag sha256:nginxNEW)`.
  - Existing `--recreate reports each service` keeps passing.

- [ ] **Step 2: Run** `bash tests/test_update.sh` - Expected: new tests FAIL.

- [ ] **Step 3: Implement** `_dports_verify_recreate` and the logging in `_dports_compose_up` (when logging is on, `tee` the command output to a temp file and take the exit status from `PIPESTATUS`; with logging off keep the current call). Apply to the systemd branch too.

- [ ] **Step 4: Run** `make check` and `make test` - Expected: all PASS.

- [ ] **Step 5: Commit** `feat: verify that recreated containers run the new image`

### Task 4: Version 2.7.0 and documentation

**Files:**
- Modify: `dports.bash`, `dports.fish`, `dports.zsh`, `install.sh` (version), `CHANGELOG.md`, `debian/changelog`, `RELEASE.md`, `README.md`, `README.ko.md` (new "Update log" / "업데이트 로그" section: switching, path, `show`, what is recorded, that it may contain paths and image names and stays on the host, root's log under sudo).

- [ ] **Step 1:** Update versions and docs.
- [ ] **Step 2: Run** `make check && make test` and `grep -rn '2\.6\.0' dports.bash dports.fish dports.zsh install.sh` - Expected: all PASS, no 2.6.0 left in those files.
- [ ] **Step 3: Commit** `release: v2.7.0` and push to `claude/cool-galileo-jc1f98`.
