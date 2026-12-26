#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck disable=SC1091
source "$REPO_ROOT/scripts/version-pins.sh"
load_version_pins

tmp_root="$(mktemp -d)"
cleanup() {
    chmod 700 "$tmp_root/deny" 2>/dev/null || true
    # install_cursor_agent strips the write bit from its versions dir, and
    # install_agy from its version dir
    chmod -R u+w "$tmp_root" 2>/dev/null || true
    rm -rf "$tmp_root"
}
trap cleanup EXIT

fake_bin="$tmp_root/fake-bin"
fake_home="$tmp_root/home"
mkdir -p "$fake_bin" "$fake_home"

cat >"$fake_bin/npm" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

prefix_file="${DEVA_HOME}/.npm-prefix"
cmd="${1:-}"
shift || true

case "$cmd" in
config)
    [ "${1:-}" = "set" ] || exit 1
    [ "${2:-}" = "prefix" ] || exit 1
    printf '%s\n' "${3:-}" >"$prefix_file"
    ;;
install)
    mkdir -p "$DEVA_HOME/.npm-global/bin"
    for bin in claude codex gemini grok kimi opencode pi dsh; do
        cat >"$DEVA_HOME/.npm-global/bin/$bin" <<'BIN'
#!/usr/bin/env bash
case "$(basename "$0")" in
  claude) echo "__CLAUDE_CODE_VERSION__ (Claude Code)" ;;
  codex) echo "codex-cli __CODEX_VERSION__" ;;
  gemini) echo "__GEMINI_CLI_VERSION__" ;;
  grok) echo "grok __GROK_CLI_VERSION__" ;;
  kimi) echo "__KIMI_CODE_VERSION__" ;;
  opencode) echo "__OPENCODE_VERSION__" ;;
  pi) echo "__PI_CODING_AGENT_VERSION__" ;;
  dsh) echo "__DSH_VERSION__" ;;
esac
BIN
        chmod +x "$DEVA_HOME/.npm-global/bin/$bin"
    done
    # grok postinstall layout: real binary lives in ~/.grok/bin with a
    # versioned name + canonical symlink, consumed by pin_grok_platform_binary
    grok_bin_dir="$DEVA_HOME/.grok/bin"
    mkdir -p "$grok_bin_dir"
    cat >"$grok_bin_dir/grok-__GROK_CLI_VERSION__" <<'BIN'
#!/usr/bin/env bash
echo "grok __GROK_CLI_VERSION__"
BIN
    chmod +x "$grok_bin_dir/grok-__GROK_CLI_VERSION__"
    ln -sf "grok-__GROK_CLI_VERSION__" "$grok_bin_dir/grok"
    ;;
pack)
    spec="${1:?pack spec required}"
    ver="${spec##*@}"
    workdir="$(mktemp -d)"
    mkdir -p "$workdir/package/src"
    printf '%s\n' '// fake cctrace cli' >"$workdir/package/src/cli.ts"
    tar -czf "thevibeworks-cctrace-${ver}.tgz" -C "$workdir" package
    rm -rf "$workdir"
    printf 'thevibeworks-cctrace-%s.tgz\n' "$ver"
    ;;
cache)
    ;;
list)
    echo "fake npm list"
    ;;
*)
    echo "unexpected npm invocation: $cmd $*" >&2
    exit 1
    ;;
esac
EOF

sed -i \
    -e "s#__CLAUDE_CODE_VERSION__#$CLAUDE_CODE_VERSION#g" \
    -e "s#__CODEX_VERSION__#$CODEX_VERSION#g" \
    -e "s#__GEMINI_CLI_VERSION__#$GEMINI_CLI_VERSION#g" \
    -e "s#__GROK_CLI_VERSION__#$GROK_CLI_VERSION#g" \
    -e "s#__KIMI_CODE_VERSION__#$KIMI_CODE_VERSION#g" \
    -e "s#__OPENCODE_VERSION__#$OPENCODE_VERSION#g" \
    -e "s#__PI_CODING_AGENT_VERSION__#$PI_CODING_AGENT_VERSION#g" \
    -e "s#__DSH_VERSION__#$DSH_VERSION#g" \
    "$fake_bin/npm"

cat >"$fake_bin/curl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

out=""
url=""
while [[ $# -gt 0 ]]; do
    case "$1" in
    -o)
        out="$2"
        shift 2
        ;;
    http*)
        url="$1"
        shift
        ;;
    *)
        shift
        ;;
    esac
done

case "$url" in
    *"antigravity-cli/releases/download/"*)
        tarball_dir="$(mktemp -d)"
        printf '#!/usr/bin/env bash\necho "__AGY_VERSION__"\n' >"$tarball_dir/antigravity"
        chmod +x "$tarball_dir/antigravity"
        tar -czf "$out" -C "$tarball_dir" antigravity
        rm -rf "$tarball_dir"
        ;;
    *"/releases/download/"*)
        exit 22
        ;;
    *"downloads.cursor.com/lab/"*)
        tarball_dir="$(mktemp -d)"
        mkdir -p "$tarball_dir/dist-package"
        printf '#!/usr/bin/env bash\necho "__CURSOR_CLI_VERSION__"\n' \
            >"$tarball_dir/dist-package/cursor-agent"
        chmod +x "$tarball_dir/dist-package/cursor-agent"
        tar -czf "$out" -C "$tarball_dir" dist-package
        rm -rf "$tarball_dir"
        ;;
    *"/skills/atl-cli/SKILL.md")
        printf '%s\n' '# fake atlas skill' >"$out"
        ;;
    *"/skills/atl-cli/references/confluence-guidelines.md")
        printf '%s\n' 'fake confluence guidelines' >"$out"
        ;;
    *)
        echo "unexpected curl url: $url" >&2
        exit 1
        ;;
esac
EOF

cat >"$fake_bin/go" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

python3 - <<'PY'
import os
os.stat(".")
PY

mkdir -p "${GOBIN:?GOBIN is required}"
cat >"$GOBIN/ccx" <<'BIN'
#!/usr/bin/env bash
echo "ccx fake"
BIN
chmod +x "$GOBIN/ccx"
EOF

cat >"$fake_bin/bun" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

# expects: bun build --compile --outfile <path> src/cli.ts
out=""
while [[ $# -gt 0 ]]; do
    case "$1" in
    --outfile)
        out="$2"
        shift 2
        ;;
    *)
        shift
        ;;
    esac
done
[ -n "$out" ] || exit 1
mkdir -p "$(dirname "$out")"
cat >"$out" <<'BIN'
#!/usr/bin/env bash
exit 0
BIN
chmod +x "$out"
EOF

sed -i -e "s#__CURSOR_CLI_VERSION__#$CURSOR_CLI_VERSION#g" \
    -e "s#__AGY_VERSION__#$AGY_VERSION#g" "$fake_bin/curl"
chmod +x "$fake_bin/npm" "$fake_bin/curl" "$fake_bin/go" "$fake_bin/bun"

mkdir -p "$tmp_root/deny"
(
    cd "$tmp_root/deny"
    chmod 000 "$tmp_root/deny"

    output="$(
        PATH="$fake_bin:/usr/bin:/bin" \
        HOME="$fake_home" \
        DEVA_HOME="$fake_home" \
        CLAUDE_CODE_VERSION="$CLAUDE_CODE_VERSION" \
        CCTRACE_VERSION="$CCTRACE_VERSION" \
        CODEX_VERSION="$CODEX_VERSION" \
        GEMINI_CLI_VERSION="$GEMINI_CLI_VERSION" \
        GROK_CLI_VERSION="$GROK_CLI_VERSION" \
        CCX_VERSION="$CCX_VERSION" \
        DEVA_SKIP_NPM_REGISTRY_CHECK=1 \
        bash "$REPO_ROOT/scripts/install-agent-tooling.sh" 2>&1
    )"

    grep -F "Current working directory is not accessible; switching to $fake_home" <<<"$output" >/dev/null
    grep -F "Installing npm agent tooling" <<<"$output" >/dev/null
    # pin_grok_platform_binary: real binary moved to .local/bin, global bin
    # repointed at it, and the ~/.grok/bin self-update dir removed.
    test -x "$fake_home/.local/bin/grok"
    test -L "$fake_home/.npm-global/bin/grok"
    [ "$(readlink "$fake_home/.npm-global/bin/grok")" = "$fake_home/.local/bin/grok" ]
    test ! -e "$fake_home/.grok/bin"
    grep -F "Installing Cursor CLI pinned to $CURSOR_CLI_VERSION" <<<"$output" >/dev/null
    grep -F "cursor-agent installed" <<<"$output" >/dev/null
    test -x "$fake_home/.local/bin/cursor-agent"
    [ "$("$fake_home/.local/bin/cursor-agent")" = "$CURSOR_CLI_VERSION" ]
    # updater-starving write-bit strip
    test ! -w "$fake_home/.local/share/cursor-agent/versions"
    grep -F "Installing Antigravity CLI (agy) pinned to $AGY_VERSION" <<<"$output" >/dev/null
    grep -F "agy installed" <<<"$output" >/dev/null
    # ~/.local/bin/agy is the path agy writes into its agentapi shim; the
    # binary itself sits behind it in a versioned dir.
    test -L "$fake_home/.local/bin/agy"
    [ "$(readlink "$fake_home/.local/bin/agy")" = "$fake_home/.local/share/agy/$AGY_VERSION/agy" ]
    [ "$("$fake_home/.local/bin/agy")" = "$AGY_VERSION" ]
    # the pin's only defence: agy's updater skips a directory it cannot write
    test ! -w "$fake_home/.local/share/agy/$AGY_VERSION"
    test ! -w "$fake_home/.local/share/agy/$AGY_VERSION/agy"
    grep -F "Installing ccx pinned to $CCX_VERSION" <<<"$output" >/dev/null
    grep -F "falling back to go install" <<<"$output" >/dev/null
    grep -F "ccx installed" <<<"$output" >/dev/null
    test -x "$fake_home/.local/bin/ccx"
    grep -F "Installing cctrace pinned to $CCTRACE_VERSION" <<<"$output" >/dev/null
    grep -F "cctrace installed" <<<"$output" >/dev/null
    test -x "$fake_home/.local/bin/cctrace"
)

# agy on its own layer (the stage both Dockerfiles run), three times into one
# home. The second run finds the pin in place and leaves it. The third has lost
# the link, so it reinstalls past the write bit the first run stripped.
agy_home="$tmp_root/home-agy"
mkdir -p "$agy_home"
for want in "agy installed" "agy $AGY_VERSION already installed" "agy installed"; do
    output="$(
        PATH="$fake_bin:/usr/bin:/bin" \
        HOME="$agy_home" \
        DEVA_HOME="$agy_home" \
        DEVA_TOOLING_STAGE=agy \
        bash "$REPO_ROOT/scripts/install-agent-tooling.sh" 2>&1
    )"
    grep -F "$want" <<<"$output" >/dev/null
    [ "$want" = "agy installed" ] || rm "$agy_home/.local/bin/agy"
done
[ "$("$agy_home/.local/bin/agy")" = "$AGY_VERSION" ]
test ! -e "$agy_home/.npm-global"

# A binary that reports another version is the wrong asset: fail the build.
if output="$(
    PATH="$fake_bin:/usr/bin:/bin" \
    HOME="$tmp_root/home-agy-mismatch" \
    DEVA_HOME="$tmp_root/home-agy-mismatch" \
    DEVA_TOOLING_STAGE=agy \
    AGY_VERSION=0.0.0-not-the-pin \
    bash "$REPO_ROOT/scripts/install-agent-tooling.sh" 2>&1
)"; then
    echo "expected the agy version mismatch to fail the install" >&2
    exit 1
fi
grep -F "agy reports version '$AGY_VERSION', expected '0.0.0-not-the-pin'" <<<"$output" >/dev/null

# Empty pin = an image built without agy: skipped, nothing installed, green.
output="$(
    PATH="$fake_bin:/usr/bin:/bin" \
    HOME="$tmp_root/home-agy-disabled" \
    DEVA_HOME="$tmp_root/home-agy-disabled" \
    DEVA_TOOLING_STAGE=agy \
    AGY_VERSION="" \
    bash "$REPO_ROOT/scripts/install-agent-tooling.sh" 2>&1
)"
grep -F "AGY_VERSION is empty; skipping the Antigravity CLI" <<<"$output" >/dev/null
test ! -e "$tmp_root/home-agy-disabled/.local/bin/agy"
test ! -e "$tmp_root/home-agy-disabled/.local/share/agy"

