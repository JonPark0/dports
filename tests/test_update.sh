#!/usr/bin/env bash
# Tests for `dports update` against tests/fake-docker (no Docker needed).
# Usage: tests/test_update.sh   (or: make test)

set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(dirname "$here")"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/bin"
ln -s "$here/fake-docker" "$work/bin/docker"
export PATH="$work/bin:$PATH"
export DPORTS_ENGINES=docker    # only the fake docker, whatever else is installed
export XDG_CONFIG_HOME="$work/cfg" XDG_STATE_HOME="$work/st"   # never the real config or log
unset DPORTS_LOG

fails=0
pass() { printf '  ok    %s\n' "$1"; }
fail() { printf '  FAIL  %s\n' "$1"; fails=$(( fails + 1 )); }
expect() {  # expect DESCRIPTION OUTPUT REGEX
    if grep -Eq -- "$3" <<<"$2"; then pass "$1"; else fail "$1"; printf '%s\n' "$2" | sed 's/^/        | /'; fi
}
reject() {  # reject DESCRIPTION OUTPUT REGEX
    if grep -Eq -- "$3" <<<"$2"; then fail "$1"; printf '%s\n' "$2" | sed 's/^/        | /'; else pass "$1"; fi
}
fresh() { rm -rf "$work/state"; mkdir -p "$work/state"; export FAKE_STATE="$work/state"; }

# Compose project directories of the fixture (dports cds into them to recreate)
export FAKE_ROOT="$work/srv"
mkdir -p "$FAKE_ROOT/site" "$FAKE_ROOT/my app"

run_bash() { bash "$root/dports.bash" "$@" 2>&1 </dev/null; }

echo "dports update (bash)"

fresh
out=$(run_bash -C update --check)
expect "update available is detected"        "$out" '^nginx:latest +update +web, proxy$'
expect "matching digest is current"          "$out" '^postgres:16 +current +db$'
expect "image without registry digest is local" "$out" '^myapp:dev +local +app$'
expect "digest reference is pinned"          "$out" '^redis@sha256:1+ +pinned +cache$'
expect "unreachable registry is unknown"     "$out" '^registry.example.com/team/api:1 +unknown +priv$'
expect "summary counts updates"              "$out" '^11 image\(s\) checked, 1 with updates\.$'
reject "a moved index with the same platform image is not outdated" "$out" 'cd .*/pg && docker compose'
[[ ! -e "$work/state/pulls" ]] && pass "--check pulls nothing" || fail "--check pulls nothing"
expect "bare name missing on Docker Hub is local (containerd store)" "$out" '^mysite +local +site$'
expect "rate limit is unknown"               "$out" '^someone/tool:2 +unknown +hub$'
expect "--check lists containers running an older image" "$out" "^  cd $FAKE_ROOT/my\\\\ app && docker compose up -d app\$"
expect "a container outside Compose is recreated by hand" "$out" '^  db [(]not managed by Compose'
cols=$(awk '/^$/ { exit } NR > 1 { print index($0, " " $2 " ") }' <<<"$out" | sort -u | wc -l)
[[ "$cols" == 1 ]] && pass "status column stays aligned with a name over 50 characters" \
    || { fail "status column stays aligned with a name over 50 characters"; printf '%s\n' "$out" | sed 's/^/        | /'; }

fresh
out=$(run_bash update -C)
expect "no terminal falls back to the report" "$out" 'Not a terminal: nothing was pulled'
[[ ! -e "$work/state/pulls" ]] && pass "no terminal pulls nothing" || fail "no terminal pulls nothing"

fresh
out=$(run_bash -C update --yes)
pulls=$(cat "$work/state/pulls" 2>/dev/null)
[[ "$pulls" == "nginx:latest" ]] && pass "--yes pulls only images with updates" \
    || { fail "--yes pulls only images with updates"; echo "        | pulled: $pulls"; }
expect "pull result is reported"             "$out" 'nginx:latest +updated$'
expect "pulled images get a recreate hint"   "$out" "^  cd $FAKE_ROOT/site && docker compose up -d proxy web\$"
[[ ! -e "$work/state/compose" ]] && pass "--yes alone recreates nothing" || fail "--yes alone recreates nothing"

fresh
out=$(run_bash -C update --yes --recreate)
calls=$(cat "$work/state/compose" 2>/dev/null)
expect "--recreate runs compose in the project directory" "$calls" "^$FAKE_ROOT/site\\|site\\|web\$"
expect "--recreate also recreates already outdated services" "$calls" "^$FAKE_ROOT/my app\\|myapp\\|app\$"
expect "--recreate reports each service"     "$out" '^  site/proxy +recreated$'
reject "recreated services get no hint"      "$out" 'docker compose up -d'
expect "containers outside Compose still get a hint" "$out" '^  db [(]not managed by Compose'

out=$(run_bash update --check --recreate)
expect "--check and --recreate are exclusive" "$out" 'cannot be combined'

fresh
out=$(FAKE_BUILDX=0 FAKE_ARCH=armv7l run_bash -C update --check)
expect "arm/v7 host matches the v7 manifest, not v5" "$out" '^multi:latest +current +multi$'
out=$(FAKE_BUILDX=0 FAKE_ARCH=x86_64 run_bash -C update --check)
expect "amd64 host compares the amd64 manifest" "$out" '^multi:latest +update +multi$'

fresh
out=$(run_bash -C update --check)
expect "a pipe gets every container"         "$out" '^shared:1 +current +deploytest-db-1, forgejo-db, site-insights-db-1, palnarium-db-1, nphani-database, umami-db$'

# On a terminal the CONTAINERS column is fitted to the width (script(1) gives a pty).
# The widest image name is 78 characters, so 150 columns leave 60 for the list.
if command -v script >/dev/null 2>&1; then
    tty_out=$(COLUMNS=150 script -qec "bash '$root/dports.bash' -C update --check" /dev/null 2>&1 </dev/null | tr '\r' '\n')
    line=$(grep '^shared:1 ' <<<"$tty_out")
    expect "a terminal gets the names that fit plus +N more" "$line" '^shared:1 +current +deploytest-db-1, forgejo-db, site-insights-db-1, \+3 more$'
    wide=$(grep -v 'Checking' <<<"$tty_out" | awk 'length($0) > 149')
    [[ -z "$wide" ]] && pass "no report line is wider than the terminal" \
        || { fail "no report line is wider than the terminal"; printf '%s\n' "$wide" | sed 's/^/        | /'; }
fi

# The reason shown under the checklist (no terminal needed: call the check directly)
reason() { bash -c "source '$root/dports.bash'; dports --help >/dev/null; _dports_check_image_update '$1' linux/amd64"; }
expect "local reason names Docker Hub"       "$(reason mysite)" $'^local\tNot on Docker Hub: built locally$'
expect "rate limit reason"                   "$(reason someone/tool:2)" 'rate limit reached'
expect "private registry reason names host"  "$(reason registry.example.com/team/api:1)" '^unknown.Access denied: private image. [(]docker login registry[.]example[.]com[)]$'

out=$(run_bash update --bogus)
expect "unknown update option is rejected"   "$out" 'Unknown update option: --bogus'
out=$(run_bash update --help)
expect "update has its own help"             "$out" 'Pull every image that has an update'

echo "dports update log"
logf="$work/st/dports/update.log"
rm -rf "$work/st"; fresh
run_bash -C update --check >/dev/null
[[ ! -e "$work/st/dports" ]] && pass "logging off writes nothing" || fail "logging off writes nothing"
fresh
DPORTS_LOG=on run_bash -C update --yes >/dev/null
log=$(cat "$logf" 2>/dev/null)
[[ "$(grep -c '^=== dports update ' <<<"$log")" == 1 ]] && pass "a run writes one header" || { fail "a run writes one header"; printf '%s\n' "$log" | sed 's/^/        | /'; }
ver=$(sed -n 's/^DPORTS_VERSION="\(.*\)"/\1/p' "$root/dports.bash")
expect "header has the version"              "$log" "^  version: ${ver//./\\.}$"
expect "header has the arguments"            "$log" '^  args: --yes$'
expect "header has the engines"              "$log" '^  engines: docker$'
expect "header has the platform"             "$log" '^  platform: linux/amd64$'
expect "header has the server version"       "$log" '^  server: docker 27\.3\.1$'
expect "header has the compose version"      "$log" '^  compose: 2\.29\.7$'
expect "the run ends with its status"        "$log" '^=== end status 0 '
[[ "$(grep -c '^\[check\]' <<<"$log")" == 11 && "$(grep -c '^  result:' <<<"$log")" == 11 ]] \
    && pass "every check is recorded whole" || { fail "every check is recorded whole"; printf '%s\n' "$log" | sed 's/^/        | /'; }
rec=$(awk '/^\[check\] nginx:latest /{f=1;print;next} /^[[=]/{f=0} f' <<<"$log")
expect "check records the local image"       "$rec" '^  local: sha256:nginxOLD$'
expect "check records the method"            "$rec" '^  method: buildx$'
expect "check records the registry digest"   "$rec" '^  remote: sha256:nginxIDX2$'
expect "check records the result"            "$rec" '^  result: update'
rec=$(awk '/^\[check\] registry.example.com\/team\/api:1 /{f=1;print;next} /^[[=]/{f=0} f' <<<"$log")
expect "check keeps the registry error"      "$rec" '401 Unauthorized'
rec=$(awk '/^\[pull\] nginx:latest /{f=1;print;next} /^[[=]/{f=0} f' <<<"$log")
expect "pull records the image before"       "$rec" '^  before: sha256:nginxOLD$'
expect "pull records the image after"        "$rec" '^  after: sha256:nginxNEW$'
expect "pull records the exit status"        "$rec" '^  exit: 0$'
expect "pull records the output"             "$rec" '^    Status: Downloaded newer image for nginx:latest$'
fresh
mkdir -p "${logf%/*}"; head -c 1100000 /dev/zero | tr '\0' x > "$logf"
DPORTS_LOG=on run_bash -C update --check >/dev/null
[[ "$(wc -c < "$logf.1")" == 1100000 ]] && pass "a log over 1 MB is moved aside" || fail "a log over 1 MB is moved aside"
[[ "$(head -c 18 "$logf")" == "=== dports update " ]] && pass "the new log starts fresh" || fail "the new log starts fresh"
rm -rf "$work/st"; : > "$work/st"; fresh
out=$(XDG_STATE_HOME="$work/st" DPORTS_LOG=on run_bash -C update --check)
expect "an unwritable log is reported"       "$out" 'cannot write the log'
expect "the update still runs without it"    "$out" '^nginx:latest +update'
rm -f "$work/st"

fresh
out=$(FAKE_COMPOSE_NOOP=1 run_bash -C update --yes --recreate)
expect "a recreate that changed nothing is failed" "$out" '^  site/proxy +failed$'
expect "the failure says why"                "$out" 'still runs the old image after recreating'
reject "it is not reported as recreated"     "$out" '^  site/proxy +recreated$'
expect "it still gets a recreate hint"       "$out" "^  cd $FAKE_ROOT/site && docker compose up -d proxy web\$"
fresh; rm -rf "$work/st"
DPORTS_LOG=on run_bash -C update --yes --recreate >/dev/null
rec=$(awk '/^\[recreate\] site\/proxy /{f=1;print;next} /^[[=]/{f=0} f' "$work/st/dports/update.log")
expect "recreate is recorded"                "$rec" '^\[recreate\] site/proxy \(docker\)$'
expect "recreate records the directory"      "$rec" "^  dir: $FAKE_ROOT/site\$"
expect "recreate records the command"        "$rec" '^  command: docker compose -p site -f .*compose\.yaml up -d --no-deps proxy$'
expect "recreate records the exit status"    "$rec" '^  exit: 0$'
expect "recreate records the output"         "$rec" '^    +Container site-proxy-1  Recreated$'
expect "recreate records the check"          "$rec" '^  verify: proxy runs sha256:nginxNEW \(tag sha256:nginxNEW\)$'
rm -rf "$work/st"

fresh
out=$(FAKE_COMPOSE_RENAME=1 run_bash -C update --yes --recreate)
expect "a container renamed by the recreate is recreated" "$out" '^  site/proxy +recreated$'
reject "a renamed container is not reported missing" "$out" 'was not found after recreating'
fresh; rm -rf "$work/st"
FAKE_COMPOSE_NOOP=1 DPORTS_LOG=on run_bash -C update --yes --recreate >/dev/null
rec=$(awk '/^\[recreate\] site\/proxy /{f=1;print;next} /^[[=]/{f=0} f' "$work/st/dports/update.log")
expect "the log keeps compose's own exit status" "$rec" '^  exit: 0$'
expect "the log says the check failed"       "$rec" '^  check: failed$'
rm -rf "$work/st"; mkdir -p "$work/st/dports/update.log"; fresh
out=$(DPORTS_LOG=on run_bash -C update --check)
expect "an unopenable log is reported once"  "$out" 'cannot write the log'
reject "the shell's own error is not shown"  "$out" 'Is a directory'
rm -rf "$work/st"

echo "dports log"
cfg="$work/cfg/dports/config" logf="$work/st/dports/update.log"
rm -rf "$work/cfg" "$work/st"
out=$(run_bash log)
expect "log status is off by default"        "$out" '^Logging: off'
run_bash log on >/dev/null
[[ "$(grep -c '^log=on$' "$cfg" 2>/dev/null)" == 1 ]] && pass "log on writes the user config" \
    || { fail "log on writes the user config"; sed 's/^/        | /' "$cfg" 2>/dev/null; }
out=$(run_bash log status)
expect "status names where it was set"      "$out" "^Logging: on \(set in $work/cfg/dports/config\)"
printf 'engines=docker\nlog = off   # old\n' > "$cfg"
run_bash log on >/dev/null
if [[ "$(cat "$cfg")" == $'engines=docker\nlog=on' ]]; then pass "log on replaces an existing line"
else fail "log on replaces an existing line"; sed 's/^/        | /' "$cfg"; fi
printf 'engines=docker' > "$cfg"
run_bash log on >/dev/null
if [[ "$(cat "$cfg")" == $'engines=docker
log=on' ]]; then pass "log on keeps a last line without a newline"
else fail "log on keeps a last line without a newline"; sed 's/^/        | /' "$cfg"; fi
run_bash log off >/dev/null
out=$(run_bash log)
expect "log off switches it off"             "$out" '^Logging: off'
out=$(DPORTS_LOG=on run_bash log)
expect "DPORTS_LOG wins over the config"     "$out" '^Logging: on \(set in DPORTS_LOG\)'
out=$(DPORTS_LOG=on run_bash log off)
expect "log off warns about DPORTS_LOG"      "$out" 'DPORTS_LOG'
printf 'log=maybe\n' > "$cfg"
out=$(run_bash log)
expect "an invalid value counts as off"      "$out" '^Logging: off'
expect "an invalid value is named"           "$out" "invalid value 'maybe'"
out=$(run_bash log path)
[[ "$out" == "$logf" ]] && pass "log path prints the log file" || { fail "log path prints the log file"; echo "        | $out"; }
out=$(run_bash log show); rc=$?
expect "show before any run says so"         "$out" 'No log yet'
[[ $rc == 0 ]] && pass "show before any run succeeds" || fail "show before any run succeeds"
mkdir -p "${logf%/*}"
printf '=== dports update A ===\nrun a\n=== dports update B ===\nrun b\n=== dports update C ===\nrun c\n' > "$logf"
out=$(run_bash log show)
expect "show prints the last run"            "$out" '^run c$'
reject "show prints only the last run"       "$out" '^run b$'
out=$(run_bash log show 2)
expect "show 2 prints two runs"              "$out" '^run b$'
reject "show 2 leaves older runs out"        "$out" '^run a$'
out=$(run_bash log bogus); rc=$?
expect "unknown log option is rejected"      "$out" 'Unknown log option: bogus'
[[ $rc == 1 ]] && pass "unknown log option fails" || fail "unknown log option fails"
rm -rf "$work/cfg" "$work/st"

if command -v fish >/dev/null 2>&1; then
    echo "dports update (fish delegates to dports.bash)"
    fresh
    out=$(fish --no-config -c "source '$root/dports.fish'; dports -C update --check" 2>&1 </dev/null)
    expect "fish runs the bash implementation"  "$out" '^nginx:latest +update +web, proxy$'
    out=$(fish --no-config -c "source '$root/dports.fish'; dports update --bogus" 2>&1 </dev/null)
    expect "fish passes update options through" "$out" 'Unknown update option: --bogus'
fi

echo
if (( fails )); then echo "$fails test(s) failed"; exit 1; fi
echo "All tests passed"
