#!/usr/bin/env bash
# herdr/deva-herdr against a fake herdr CLI (reads one snapshot file) and a
# fake socket (nc or socat; applies workspace.rename and move_block to the
# snapshot the way the server does). Real git repos, so names sees what it
# would on a host.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
CLI="$REPO_ROOT/herdr/deva-herdr"

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); echo "  ok: $1"; }
fail() { FAIL=$((FAIL + 1)); printf '  FAIL: %s\n--- expected\n%s\n--- actual\n%s\n' "$1" "$2" "$3" >&2; }
assert_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "$2" "$3"; fi; }
assert_match() { if printf '%s\n' "$3" | grep -Eq "$2"; then pass "$1"; else fail "$1" "/$2/" "$3"; fi; }

for dep in jq git python3; do
    command -v "$dep" >/dev/null 2>&1 || { echo "skip: $dep missing"; exit 0; }
done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
src=$work/src

git init -q "$src/WIP"
git init -q "$src/deva"
mkdir -p "$src/WIP/260901_api/cmd" "$src/WIP/260901_api-v2" "$src/WIP/261008_skills" \
    "$src/WIP/260801_skills" "$src/wt/deva-feat" "$src/zzz" "$src/plain"

# The CLI refuses a path that is not a socket; nothing listens on it.
python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$work/herdr.sock"

mkdir -p "$work/bin"
cat > "$work/bin/herdr" <<'EOF'
#!/bin/sh
snap=$FAKE/snap.json
case "$1 $2" in
  "api snapshot") cat "$snap" ;;
  "workspace list") jq '{result: {workspaces: .result.snapshot.workspaces}}' "$snap" ;;
  "pane list") jq '{result: {panes: .result.snapshot.panes}}' "$snap" ;;
  "status server") printf 'status: running\nsocket: %s\n' "$FAKE/herdr.sock" ;;
  *) exit 9 ;;
esac
EOF
# The socket side, shared by the fake nc and the fake socat. A rename whose
# label starts with "-" is applied like any other: the socket has no argv.
cat > "$work/bin/fake-socket" <<'EOF'
#!/bin/sh
read -r req
printf '%s\n' "$req" >> "$FAKE/requests"
snap=$FAKE/snap.json
case $(printf '%s' "$req" | jq -r .method) in
  workspace.rename)
    printf '%s' "$req" | jq -r '"\(.params.workspace_id) \(.params.label)"' >> "$FAKE/renames"
    jq --argjson p "$(printf '%s' "$req" | jq -c .params)" \
      '(.result.snapshot.workspaces[] | select(.workspace_id == $p.workspace_id) | .label) = $p.label' \
      "$snap" > "$snap.tmp" && mv "$snap.tmp" "$snap"
    printf '{"id":"x","result":{"type":"ok"}}\n' ;;
  workspace.move_block)
    printf '%s' "$req" | jq -c '.params.workspace_ids' > "$FAKE/ids.json"
    jq --slurpfile ids "$FAKE/ids.json" '.result.snapshot.workspaces |=
      (INDEX(.workspace_id) as $by | [$ids[0][] | $by[.]])' \
      "$snap" > "$snap.tmp" && mv "$snap.tmp" "$snap"
    printf '{"id":"x","result":{"type":"workspace_list"}}\n' ;;
  agent.view.*) printf '{"id":"x","result":{"type":"agent_view","active":true}}\n' ;;
  *) printf '{"id":"x","error":{"code":"unknown","message":"fake socket: unknown method"}}\n' ;;
esac
EOF
# nc -h lists -U, as BSD and OpenBSD nc do, unless NC_NO_UNIX is set, as
# with netcat-traditional and busybox.
cat > "$work/bin/nc" <<'EOF'
#!/bin/sh
if [ "${1:-}" = -h ]; then
  if [ -n "${NC_NO_UNIX:-}" ]; then echo "usage: nc [-hlnuvz] host port" >&2; else echo "  -U  Use UNIX domain socket" >&2; fi
  exit 1
fi
[ -z "${NC_NO_UNIX:-}" ] || { echo "nc: invalid option -- U" >&2; exit 1; }
echo nc >> "$FAKE/transport"
exec "$FAKE/bin/fake-socket"
EOF
cat > "$work/bin/socat" <<'EOF'
#!/bin/sh
echo socat >> "$FAKE/transport"
exec "$FAKE/bin/fake-socket"
EOF
chmod 755 "$work/bin/herdr" "$work/bin/fake-socket" "$work/bin/nc" "$work/bin/socat"

run() {
    rm -f "$work/requests" "$work/renames" "$work/transport"
    FAKE=$work PATH="$work/bin:$PATH" HOME=$src XDG_STATE_HOME=$work/state \
        HERDR_SOCKET_PATH='' sh "$CLI" "$@"
}
order() { jq -r '[.result.snapshot.workspaces[].workspace_id] | join(" ")' "$work/snap.json"; }
sent() { [ -f "$work/requests" ] && wc -l < "$work/requests" | tr -d ' ' || echo 0; }
renames() { cat "$work/renames" 2>/dev/null || true; }

# Workspaces as "id label", panes as "workspace dir [agent status title]".
# Labels are what herdr shows: the git root's name, so WIP for every
# project in the catch-all. w6 was named by hand. w7 is a linked worktree
# of deva. w8's first pane is a shell in zzz, but its agent works in
# skills. w9 sits at the root everything else is under. w3's pane printed
# a cwd of deva (OSC 7); its foreground process is in 260901_api, and that
# is the one that counts.
jq -n --arg src "$src" '
  [["w1","WIP"],["w2","deva"],["w3","WIP"],["w4","WIP"],["w5","WIP"],["w6","mine"],
   ["w7","deva-feat"],["w8","zzz"],["w9","src"],["wA","WIP"]] as $ws
  | [["w1","WIP/261008_skills"],["w2","deva"],["w3","WIP/260901_api"],["w4","WIP/260901_api/cmd"],
     ["w5","WIP/260901_api-v2"],["w6","deva"],["w7","wt/deva-feat"],["w8","zzz"],
     ["w8","WIP/261008_skills","claude","working","[CC]","Refactoring the parser"],
     ["w8","deva","codex","blocked",null,null],["w9",""],["wA","WIP/260801_skills"]] as $panes
  | def path: if . == "" then $src else "\($src)/\(.)" end;
  {result: {snapshot: {version: "0.9.5",
    workspaces: [$ws[] | {workspace_id: .[0], label: .[1], tab_count: 1,
      pane_count: (.[0] as $id | [$panes[] | select(.[0] == $id)] | length),
      worktree: (if .[0] == "w7" then {is_linked_worktree: true, repo_root: "\($src)/deva",
        checkout_path: "\($src)/wt/deva-feat", repo_key: "deva", repo_name: "deva"} else null end)}],
    panes: [$panes | to_entries[] | .key as $i | .value
      | {workspace_id: .[0], pane_id: "\(.[0]):p\($i)", agent: .[2],
         foreground_cwd: (.[1] | path), cwd: (if .[0] == "w3" then "\($src)/deva" else .[1] | path end)}],
    agents: [$panes | to_entries[] | .key as $i | .value | select(.[2] != null)
      | {workspace_id: .[0], pane_id: "\(.[0]):p\($i)", cwd: (.[1] | path),
         foreground_cwd: (.[1] | path), agent: .[2],
         agent_status: .[3], display_agent: .[4], terminal_title_stripped: .[5]}]}}}
' > "$work/snap.json"

echo "=== cli surface ==="
assert_eq "version" "deva-herdr 0.1.0" "$(run --version)"
assert_match "order --help" 'directory order' "$(run order --help)"
assert_match "help publish" 'fleet[.]json' "$(run help publish)"
rc=0; run bogus >/dev/null 2>&1 || rc=$?
assert_eq "unknown command exits 2" "2" "$rc"
rc=0; run order --clear >/dev/null 2>&1 || rc=$?
assert_eq "--clear is agents only" "1" "$rc"

echo "=== dry runs change nothing ==="
run sync -n >/dev/null
assert_eq "no requests" "0" "$(sent)"
assert_eq "no renames" "" "$(renames)"
assert_eq "no fleet written" "no" "$([ -e "$work/state/deva/herdr/fleet" ] && echo yes || echo no)"

echo "=== names ==="
# skills takes the dateless name first; 260801_skills is another project,
# so it keeps its date. api/cmd is api's project: numbered. w6 is yours,
# w8 and w9 are herdr's own names: untouched.
run names -q
assert_eq "first naming" "w1 skills
w3 api
w4 api 2
w5 api-v2
wA 260801_skills" "$(renames)"
run names -q
assert_eq "steady: no renames" "" "$(renames)"

# You rename w1: yours now, never touched. w5's pane leaves the catch-all
# for deva's repo, so its name follows, numbered after w2's.
jq --arg d "$src/deva" '(.result.snapshot.workspaces[] | select(.workspace_id == "w1") | .label) = "hers"
  | (.result.snapshot.panes[] | select(.workspace_id == "w5") | .cwd, .foreground_cwd) = $d' \
  "$work/snap.json" > "$work/snap.tmp" && mv "$work/snap.tmp" "$work/snap.json"
run names -q
assert_eq "name follows the directory" "w5 deva 2" "$(renames)"
if grep -q '^w1	' "$work/state/deva/herdr/names"; then
    fail "hand rename drops the claim" "no claim on w1" "$(grep '^w1	' "$work/state/deva/herdr/names")"
else
    pass "hand rename drops the claim"
fi
# Put w5 back for the order checks.
jq --arg d "$src/WIP/260901_api-v2" '(.result.snapshot.panes[] | select(.workspace_id == "w5") | .cwd, .foreground_cwd) = $d' \
  "$work/snap.json" > "$work/snap.tmp" && mv "$work/snap.tmp" "$work/snap.json"
run names -q

echo "=== order ==="
# api/cmd stays under api, not behind api-v2, whose name only starts the
# same. w8 sorts by its agent's directory. w7 sorts as its repository,
# after the two workspaces already in it.
assert_eq "dry run" "  1 <-   9  src            ~
  2 <-  10  260801_skills  ~/WIP/260801_skills
  3         api            ~/WIP/260901_api
  4         api 2          ~/WIP/260901_api/cmd
  5         api-v2         ~/WIP/260901_api-v2
  6 <-   1  hers           ~/WIP/261008_skills
  7 <-   8  zzz            ~/WIP/261008_skills
  8 <-   2  deva           ~/deva
  9 <-   6  mine           ~/deva
 10 <-   7  deva-feat      ~/deva
DRY-RUN: 7 of 10 workspaces would move" "$(run order -n)"
assert_eq "dry run sends nothing" "0" "$(sent)"
assert_eq "applied" "moved 7 of 10 workspaces" "$(run order)"
assert_eq "one atomic request" "1" "$(sent)"
assert_eq "order" "w9 wA w3 w4 w5 w1 w8 w2 w6 w7" "$(order)"
assert_eq "steady" "in order: 10 workspaces" "$(run order)"
assert_eq "steady sends nothing" "0" "$(sent)"

echo "=== agents ==="
run agents -q
assert_eq "view set" '{"method":"agent.view.set","source":"deva","label":"attention","sort":"attention:desc workspace_order:asc tab_order:asc pane_order:asc"}' \
    "$(jq -c '{method, source: .params.source, label: .params.label,
      sort: ([.params.sort[] | "\(.field):\(.order // "asc")"] | join(" "))}' "$work/requests")"
run agents --clear -q
assert_eq "view clear" '{"method":"agent.view.clear","source":"deva"}' \
    "$(jq -c '{method, source: .params.source}' "$work/requests")"

echo "=== ls and publish ==="
want_ls="10 workspaces, 10 tabs, 12 panes. 2 agents: 1 blocked, 1 working

  1  src            ~
  2  260801_skills  ~/WIP/260801_skills
  3  api            ~/WIP/260901_api
  4  api 2          ~/WIP/260901_api/cmd
  5  api-v2         ~/WIP/260901_api-v2
  6  hers           ~/WIP/261008_skills
  7  zzz            ~/WIP/261008_skills
       working  [CC]   w8:p8  Refactoring the parser
       blocked  codex  w8:p9  ~/deva
  8  deva           ~/deva
  9  mine           ~/deva
 10  deva-feat      ~/wt/deva-feat"
assert_eq "ls" "$want_ls" "$(run ls)"
run publish -q
fleet=$work/state/deva/herdr/fleet
assert_eq "fleet.txt is ls under a timestamp" "$want_ls" "$(tail -n +2 "$fleet/fleet.txt")"
assert_match "fleet.txt header" '^# herdr fleet as of [0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z' \
    "$(head -n 1 "$fleet/fleet.txt")"
assert_eq "fleet.json shape" '{"version":1,"herdr":"0.9.5","n":10,"first":{"number":1,"id":"w9","label":"src","tabs":1,"panes":1,"agents":[]},"agent":{"pane":"w8:p9","agent":"codex","status":"blocked","title":""}}' \
    "$(jq -c '{version, herdr, n: (.workspaces | length), first: (.workspaces[0] | del(.dir)),
      agent: ([.workspaces[].agents[]][1] | del(.dir))}' "$fleet/fleet.json")"
assert_eq "no temp files left" "fleet.json fleet.txt" "$(find "$fleet" -mindepth 1 -exec basename {} \; | sort | tr '\n' ' ' | sed 's/ $//')"

echo "=== a burst of syncs ==="
# Reversed first, so workspaces sharing a directory come back reversed:
# among themselves the order is yours, not the script's.
jq '.result.snapshot.workspaces |= reverse' "$work/snap.json" > "$work/snap.tmp" \
    && mv "$work/snap.tmp" "$work/snap.json"
for _ in 1 2 3 4 5 6; do run sync -q & done
wait
assert_eq "ends sorted" "w9 wA w3 w4 w5 w8 w1 w7 w6 w2" "$(order)"
assert_eq "fleet.json follows" "w9 wA w3 w4 w5 w8 w1 w7 w6 w2" \
    "$(jq -r '[.workspaces[].id] | join(" ")' "$fleet/fleet.json")"
locks=$work/state/deva/herdr/lock
assert_eq "no lock left" "" "$(find "$locks" -mindepth 1)"

echo "=== locks a dead run left behind ==="
# A run killed by SIGKILL or HUP leaves its symlink. Its pid is gone, so
# the next run clears it instead of waiting or giving up.
sh -c 'exit 0' & dead=$!
wait "$dead"
ln -s "$dead" "$locks/run"
ln -s "$dead" "$locks/sync.wait"
assert_eq "runs past a dead holder" "in order: 10 workspaces" "$(run sync | grep 'in order')"
assert_eq "and clears it" "" "$(find "$locks" -mindepth 1)"

echo "=== a live waiter takes the work ==="
# Looks like a deva-herdr run to ps; a plain sleep is a reused pid.
sh -c 'sleep 30; :' deva-herdr & live=$!
ln -s "$live" "$locks/sync.wait"
start=$(date +%s)
run sync
assert_eq "exits at once, leaving it to the waiter" "0" "$(( $(date +%s) - start ))"
assert_eq "sent nothing" "0" "$(sent)"
assert_eq "left the waiter's lock alone" "$live" "$(readlink "$locks/sync.wait")"
rm -f "$locks/sync.wait"
kill "$live" 2>/dev/null || true

echo "=== a pid reused by something else ==="
# The holder died and its pid now belongs to an unrelated process. kill -0
# alone would call that alive and stall every run behind it.
sleep 30 & other=$!
ln -s "$other" "$locks/run"
ln -s "$other" "$locks/sync.wait"
assert_eq "not taken for a live run" "in order: 10 workspaces" "$(run sync 2>&1 | grep 'in order')"
kill "$other" 2>/dev/null || true
assert_eq "and cleared" "" "$(find "$locks" -mindepth 1)"

echo "=== a stale read never displaces a live lock ==="
# The race a stress test only hits by luck, made exact. A run holds the
# lock. A waiter read the holder before that run took it and still thinks
# it is a dead pid. At the waiter's next lock read, a third run tries to
# take the lock. Only a waiter that moved the live lock aside lets it in.
helpers=$work/helpers.sh
# holder, alive and grab sit together, up to release (or take_lock).
awk '/^holder\(\) \{/ { on = 1 } /^(release|take_lock)\(\) \{/ { on = 0 } on' "$CLI" > "$helpers"
race=$work/race
mkdir -p "$race/bin"
real_readlink=$(command -v readlink)
cat > "$race/bin/readlink" <<EOF
#!/bin/sh
n=\$(cat "$race/n" 2>/dev/null || echo 0); n=\$((n + 1)); echo "\$n" > "$race/n"
[ "\$n" -ne 1 ] || { echo "\$STALE"; exit 0; }
[ "\$n" -ne 2 ] || { ln -s 99999999 "\$LOCK" 2>/dev/null && echo in > "$race/third"; }
exec "$real_readlink" "\$@"
EOF
chmod 755 "$race/bin/readlink"
sh -c 'exit 0' & dead=$!
wait "$dead"
sh -c 'sleep 30; :' deva-herdr & holder_pid=$!
ln -s "$holder_pid" "$race/run"
PATH="$race/bin:$PATH" STALE=$dead LOCK=$race/run \
    sh -c 'die() { exit 1; }; . "$2"; grab "$1"; echo "rc=$?"' deva-herdr "$race/run" "$helpers" > "$race/out" || true
assert_eq "the waiter backs off" "rc=1" "$(cat "$race/out")"
assert_eq "no third run got in" "" "$(cat "$race/third" 2>/dev/null)"
assert_eq "the live lock is untouched" "$holder_pid" "$(readlink "$race/run")"
kill "$holder_pid" 2>/dev/null || true

# Its holder released between the waiter's ln and readlink, and another
# run took it again: the empty read is contention, not a broken lock.
rm -f "$race/n" "$race/third"
sh -c 'sleep 30; :' deva-herdr & holder_pid=$!
ln -sf "$holder_pid" "$race/run"
PATH="$race/bin:$PATH" STALE='' LOCK=$race/run \
    sh -c 'die() { echo died; exit 1; }; . "$2"; grab "$1"; echo "rc=$?"' deva-herdr "$race/run" "$helpers" > "$race/out" || true
assert_eq "an empty read backs off instead of dying" "rc=1" "$(cat "$race/out")"
kill "$holder_pid" 2>/dev/null || true

# procps cuts ps args at $COLUMNS even into a pipe. A live holder whose
# command line is long must not look dead to a hook with COLUMNS set.
pad=$(printf '/long%.0s' $(seq 1 40))
sh -c 'sleep 30; :' "$pad/deva-herdr" & holder_pid=$!
ln -sf "$holder_pid" "$race/run"
COLUMNS=40 sh -c 'die() { exit 1; }; . "$2"; grab "$1"; echo "rc=$?"' deva-herdr "$race/run" "$helpers" > "$race/out" || true
assert_eq "a long-named live holder stays alive under COLUMNS" "rc=1" "$(cat "$race/out")"
assert_eq "and keeps its lock" "$holder_pid" "$(readlink "$race/run")"
kill "$holder_pid" 2>/dev/null || true

echo "=== hostile names ==="
# A project directory named like a herdr CLI option. The rename goes over
# the socket, so it is a label like any other, and sync still publishes.
mkdir -p "$src/WIP/260902_--session=x"
jq --arg d "$src/WIP/260902_--session=x" '.result.snapshot.workspaces += [{workspace_id: "wB", label: "WIP", tab_count: 1, pane_count: 1, worktree: null}]
  | .result.snapshot.panes += [{workspace_id: "wB", pane_id: "wB:p1", cwd: $d, foreground_cwd: $d, agent: null}]' \
    "$work/snap.json" > "$work/snap.tmp" && mv "$work/snap.tmp" "$work/snap.json"
run sync -q
assert_eq "renamed over the socket" "wB --session=x" "$(renames)"
assert_eq "and published" "--session=x" \
    "$(jq -r '.workspaces[] | select(.id == "wB") | .label' "$fleet/fleet.json")"

# A title is whatever an agent sets. Control characters never reach a
# terminal or the fleet files; the JSON title is capped.
long=$(printf 'x%.0s' $(seq 1 200))
jq --arg t "$(printf 'evil\033]52;c;aGk=\007 title')" --arg long "$long" \
    '.result.snapshot.agents[0].terminal_title_stripped = $t | .result.snapshot.agents[1].terminal_title_stripped = $long' \
    "$work/snap.json" > "$work/snap.tmp" && mv "$work/snap.tmp" "$work/snap.json"
if run ls | grep -q "$(printf '\033')"; then
    fail "ls strips control characters" "no ESC" "ESC present"
else
    pass "ls strips control characters"
fi
run publish -q
assert_eq "fleet.json title cleaned" "evil?]52;c;aGk=? title" \
    "$(jq -r '[.workspaces[].agents[]][0].title' "$fleet/fleet.json")"
assert_eq "fleet.json title capped" "120" "$(jq -r '[.workspaces[].agents[]][1].title | length' "$fleet/fleet.json")"

echo "=== publish refuses to be aimed elsewhere ==="
# Only if the fleet directory were writable from a container (no :ro).
outside=$work/outside
printf 'keep\n' > "$outside"
rm -f "$fleet/fleet.txt"
ln -s "$outside" "$fleet/fleet.txt"
run publish -q
assert_eq "a planted symlink is replaced, not followed" "keep" "$(cat "$outside")"
assert_eq "fleet.txt is a file again" "file" "$([ -f "$fleet/fleet.txt" ] && [ ! -L "$fleet/fleet.txt" ] && echo file || echo other)"
rm -f "$fleet/fleet.json"
mkdir "$fleet/fleet.json"
rc=0; run publish -q 2>/dev/null || rc=$?
assert_eq "a directory in its place stops it" "1" "$rc"
assert_eq "and leaves no temp files" "fleet.json fleet.txt" \
    "$(find "$fleet" -mindepth 1 -maxdepth 1 -exec basename {} \; | sort | tr '\n' ' ' | sed 's/ $//')"
rmdir "$fleet/fleet.json"

# A container watching a writable fleet dir swaps any new temp file for a
# symlink before the host writes it. The jq wrapper plays that container,
# mid-publish. The host must never write through what it finds there.
real_jq=$(command -v jq)
cat > "$work/bin/jq" <<EOF
#!/bin/sh
if [ -n "\${ATTACK_DIR:-}" ]; then
  for f in "\$ATTACK_DIR"/.fleet*; do
    [ -f "\$f" ] && [ ! -L "\$f" ] && rm -f "\$f" && ln -s "\$ATTACK_TARGET" "\$f"
  done
fi
exec "$real_jq" "\$@"
EOF
chmod 755 "$work/bin/jq"
printf 'keep\n' > "$outside"
ATTACK_DIR=$fleet ATTACK_TARGET=$outside run publish -q
assert_eq "a temp file swapped mid-publish is not written through" "keep" "$(cat "$outside")"
assert_eq "nothing but the two files in the fleet dir" "fleet.json fleet.txt" \
    "$(find "$fleet" -mindepth 1 -maxdepth 1 -exec basename {} \; | sort | tr '\n' ' ' | sed 's/ $//')"
rm -f "$work/bin/jq"

echo "=== transport ==="
run agents -q
assert_eq "nc when it has -U" "nc" "$(cat "$work/transport")"
NC_NO_UNIX=1 run agents -q
assert_eq "socat when nc has no -U" "socat" "$(cat "$work/transport")"

echo
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
