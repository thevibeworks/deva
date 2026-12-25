#!/bin/bash
# install-agent-tooling.sh - Install pinned agent CLIs into the image

set -euo pipefail

: "${DEVA_HOME:?DEVA_HOME is required}"
: "${CLAUDE_CODE_VERSION:?CLAUDE_CODE_VERSION is required}"
: "${CODEX_VERSION:?CODEX_VERSION is required}"
: "${GEMINI_CLI_VERSION:?GEMINI_CLI_VERSION is required}"
: "${GROK_CLI_VERSION:?GROK_CLI_VERSION is required}"
: "${KIMI_CODE_VERSION:?KIMI_CODE_VERSION is required}"
: "${OPENCODE_VERSION:?OPENCODE_VERSION is required}"
: "${PI_CODING_AGENT_VERSION:?PI_CODING_AGENT_VERSION is required}"
: "${DSH_VERSION:?DSH_VERSION is required}"
# `?` and not `:?`: Cursor is the one CLI here with no npm package and no pin
# hook in its own installer, so an image that does not want it says so by
# leaving the pin empty. `:?` rejects empty as well as unset, which turned
# "disabled" into a build failure -- #551 has been red for a month on this one
# character. Unset is still an error, because that means versions.env is
# incomplete rather than deliberate.
: "${CURSOR_CLI_VERSION?CURSOR_CLI_VERSION is required (set it empty to build without the Cursor CLI)}"

CCTRACE_VERSION="${CCTRACE_VERSION:-0.4.0}"
CCX_VERSION="${CCX_VERSION:-v0.7.0}"
CCX_REPO="${CCX_REPO:-thevibeworks/ccx}"

log() {
    echo "==> $*"
}

warn() {
    echo "WARN: $*" >&2
}

die() {
    echo "ERR: $*" >&2
    exit 1
}

retry_cmd() {
    local attempts="$1"
    local label="$2"
    shift 2

    local attempt=1
    local delay=2
    while true; do
        log "$label (attempt $attempt/$attempts)"
        if "$@"; then
            return 0
        fi
        if [ "$attempt" -ge "$attempts" ]; then
            return 1
        fi
        warn "$label failed; retrying in ${delay}s"
        sleep "$delay"
        delay=$((delay * 2))
        attempt=$((attempt + 1))
    done
}

check_npm_registry_dns() {
    local host="${NPM_REGISTRY_HOST:-registry.npmjs.org}"

    if [ "${DEVA_SKIP_NPM_REGISTRY_CHECK:-}" = "1" ]; then
        return 0
    fi

    command -v node >/dev/null 2>&1 || return 0

    log "Checking npm registry DNS: $host"
    if node - "$host" <<'NODE' >/dev/null
const dns = require("dns");
const host = process.argv[2];
dns.lookup(host, { all: true }, (err) => {
  if (err) {
    console.error(`${err.code || "DNS_ERROR"} ${host}: ${err.message}`);
    process.exit(1);
  }
});
NODE
    then
        return 0
    fi

    warn "Cannot resolve $host from this container."
    warn "This is a Docker/VM DNS problem, not an npm package/version problem."
    if [ -f /etc/resolv.conf ]; then
        sed 's/^/resolv.conf: /' /etc/resolv.conf >&2 || true
    fi
    die "npm registry DNS lookup failed"
}

ensure_safe_cwd() {
    if stat . >/dev/null 2>&1; then
        return
    fi
    log "Current working directory is not accessible; switching to $DEVA_HOME"
    mkdir -p "$DEVA_HOME"
    cd "$DEVA_HOME"
}

detect_platform() {
    local os arch
    os="$(uname -s | tr '[:upper:]' '[:lower:]')"
    arch="$(uname -m)"

    case "$arch" in
    x86_64) arch="amd64" ;;
    aarch64 | arm64) arch="arm64" ;;
    *) die "Unsupported architecture: $arch" ;;
    esac

    case "$os" in
    linux | darwin) ;;
    *) die "Unsupported OS: $os" ;;
    esac

    printf '%s_%s' "$os" "$arch"
}

is_release_ref() {
    [[ "$1" =~ ^v?[0-9]+\.[0-9]+\.[0-9]+([-.][A-Za-z0-9.]+)?$ ]]
}

download_to() {
    local url="$1"
    local dest="$2"
    curl -fsSL "$url" -o "$dest"
}

log_proxy_config() {
    # Proxy userinfo is credential material and this output lands in build
    # logs — redact user:pass@ before printing.
    local has_proxy=0
    for var in HTTP_PROXY HTTPS_PROXY http_proxy https_proxy NO_PROXY no_proxy; do
        if [ -n "${!var:-}" ]; then
            log "  $var=$(printf '%s' "${!var}" | sed -E 's#://[^@/]*@#://***@#')"
            has_proxy=1
        fi
    done
    if [ "$has_proxy" -eq 0 ]; then
        log "  (no proxy configured)"
    fi
}

install_npm_agent_tooling() {
    log "Installing npm agent tooling"
    log "Proxy config:"
    log_proxy_config
    log "Requested versions: claude=${CLAUDE_CODE_VERSION} codex=${CODEX_VERSION} gemini=${GEMINI_CLI_VERSION} grok=${GROK_CLI_VERSION} kimi=${KIMI_CODE_VERSION} opencode=${OPENCODE_VERSION} pi=${PI_CODING_AGENT_VERSION} dsh=${DSH_VERSION}"

    mkdir -p "$DEVA_HOME/.npm-global" "$DEVA_HOME/.local/bin"
    # opencode is XDG-native; pre-create its dirs as the deva user so docker
    # never root-creates them as bind-mount-point parents at container create.
    mkdir -p "$DEVA_HOME/.config/opencode" \
        "$DEVA_HOME/.local/share/opencode" \
        "$DEVA_HOME/.local/state/opencode"
    # pi keeps everything under ~/.pi/agent; pre-create it as the deva
    # user for the same bind-mount-parent reason.
    mkdir -p "$DEVA_HOME/.pi/agent"
    # dsh keeps everything under ~/.dsh ($DSH_HOME); same reason.
    mkdir -p "$DEVA_HOME/.dsh"
    npm config set prefix "$DEVA_HOME/.npm-global"
    check_npm_registry_dns

    retry_cmd 3 "npm install agent tooling" \
        npm install -g --verbose --no-audit --no-fund \
        "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}" \
        "@openai/codex@${CODEX_VERSION}" \
        "@google/gemini-cli@${GEMINI_CLI_VERSION}" \
        "@xai-official/grok@${GROK_CLI_VERSION}" \
        "@moonshot-ai/kimi-code@${KIMI_CODE_VERSION}" \
        "opencode-ai@${OPENCODE_VERSION}" \
        "@earendil-works/pi-coding-agent@${PI_CODING_AGENT_VERSION}" \
        "@deepseek-ai/dsh@${DSH_VERSION}" \
        || die "npm install failed"

    npm cache clean --force

    log "Verifying npm agent tooling"
    "$DEVA_HOME/.npm-global/bin/claude" --version
    "$DEVA_HOME/.npm-global/bin/codex" --version
    "$DEVA_HOME/.npm-global/bin/gemini" --version
    pin_grok_platform_binary
    # kimi's npm bin is a plain symlink to dist/main.mjs (no self-update
    # trampoline, no platform binary), so it needs no pinning — just verify.
    "$DEVA_HOME/.npm-global/bin/kimi" --version
    # opencode's npm bin is a node shim that execs the platform package
    # binary from node_modules (no self-update dir shadowing) — just verify.
    "$DEVA_HOME/.npm-global/bin/opencode" --version
    # pi phones pi.dev for an update check on startup; skip it so the
    # verify works in network-restricted builds.
    PI_SKIP_VERSION_CHECK=1 "$DEVA_HOME/.npm-global/bin/pi" --version
    # dsh has no updater and no phone-home; plain verify.
    "$DEVA_HOME/.npm-global/bin/dsh" --version
    (npm list -g --depth=0 @anthropic-ai/claude-code @openai/codex @google/gemini-cli @xai-official/grok @moonshot-ai/kimi-code opencode-ai @earendil-works/pi-coding-agent @deepseek-ai/dsh || true)
}

# grok's npm postinstall puts the real binary in ~/.grok/bin (the CLI's
# self-update dir) and the npm bin is a node trampoline that resolves that
# path FIRST. At runtime a host ~/.grok mounted for auth would shadow the
# image binary (worst case: exec-format error on a host macOS binary).
# Move the binary to ~/.local/bin (first in PATH), repoint the npm bin, and
# drop ~/.grok/bin so the container always runs the image binary no matter
# what is mounted at ~/.grok.
pin_grok_platform_binary() {
    local trampoline="$DEVA_HOME/.npm-global/bin/grok"
    # Also bootstraps the canonical ~/.grok/bin layout from the per-platform
    # package in the rare case npm skipped the postinstall.
    "$trampoline" --version >/dev/null || die "grok install verification failed"

    local real_bin
    real_bin="$(readlink -f "$DEVA_HOME/.grok/bin/grok" 2>/dev/null || true)"
    [ -n "$real_bin" ] && [ -f "$real_bin" ] || die "grok binary not found under $DEVA_HOME/.grok/bin"

    mv "$real_bin" "$DEVA_HOME/.local/bin/grok"
    chmod 755 "$DEVA_HOME/.local/bin/grok"
    ln -sf "$DEVA_HOME/.local/bin/grok" "$trampoline"
    rm -rf "$DEVA_HOME/.grok/bin"

    "$DEVA_HOME/.local/bin/grok" --version
}

ccx_platform() {
    local os arch
    os="$(uname -s)"
    arch="$(uname -m)"
    case "$arch" in
    x86_64)  arch="x86_64" ;;
    aarch64|arm64) arch="arm64" ;;
    *) die "Unsupported architecture: $arch" ;;
    esac
    case "$os" in
    Linux)  os="linux" ;;
    Darwin) os="macOS" ;;
    *) die "Unsupported OS: $os" ;;
    esac
    printf '%s_%s' "$os" "$arch"
}

install_ccx_binary_from_release() {
    local ref="$1"
    local version="${ref#v}"
    local platform tmp_dir archive download_url

    platform="$(ccx_platform)"
    tmp_dir="$(mktemp -d)"
    archive="$tmp_dir/ccx.tar.gz"
    download_url="https://github.com/${CCX_REPO}/releases/download/${ref}/ccx_${version}_${platform}.tar.gz"

    log "Trying ccx release artifact: $download_url"
    if ! retry_cmd 3 "download ccx release artifact" download_to "$download_url" "$archive"; then
        rm -rf "$tmp_dir"
        return 1
    fi

    tar -xzf "$archive" -C "$tmp_dir"
    local binary
    binary=$(find "$tmp_dir" -name ccx -type f | head -1)
    [ -n "$binary" ] || die "ccx archive missing ccx binary"
    install -m 755 "$binary" "$DEVA_HOME/.local/bin/ccx"
    rm -rf "$tmp_dir"
}

go_install_ccx() {
    local ref="$1"
    (
        cd "$DEVA_HOME"
        GOBIN="$DEVA_HOME/.local/bin" go install -x "github.com/${CCX_REPO}@${ref}"
    )
}

install_ccx_skill() {
    local ref="$1"
    local download_url="https://github.com/${CCX_REPO}/releases/download/${ref}/ccx.skill"
    local tmp_dir skill_dir

    tmp_dir="$(mktemp -d)"
    skill_dir="$DEVA_HOME/.skills/ccx"

    retry_cmd 3 "download ccx skill" \
        download_to "$download_url" "$tmp_dir/ccx.skill" \
        || { rm -rf "$tmp_dir"; return 1; }

    rm -rf "$skill_dir"
    mkdir -p "$DEVA_HOME/.skills"
    unzip -qo "$tmp_dir/ccx.skill" -d "$tmp_dir/extracted" 2>/dev/null \
        || { rm -rf "$tmp_dir"; return 1; }
    if [ -d "$tmp_dir/extracted/skills/ccx" ]; then
        mv "$tmp_dir/extracted/skills/ccx" "$DEVA_HOME/.skills/ccx"
    elif [ -d "$tmp_dir/extracted/ccx" ]; then
        mv "$tmp_dir/extracted/ccx" "$DEVA_HOME/.skills/ccx"
    fi
    rm -rf "$tmp_dir"
}

install_ccx() {
    local ccx_ref="$CCX_VERSION"

    ensure_safe_cwd
    mkdir -p "$DEVA_HOME/.local/bin" "$DEVA_HOME/.skills"

    log "Installing ccx pinned to ${ccx_ref}"
    if is_release_ref "$ccx_ref"; then
        if install_ccx_binary_from_release "$ccx_ref"; then
            log "ccx binary installed from release ${ccx_ref}"
        else
            warn "No ccx release artifact for $(ccx_platform); falling back to go install"
            retry_cmd 3 "go install ccx ${ccx_ref}" go_install_ccx "$ccx_ref" \
                || die "ccx go install failed"
        fi
    else
        log "ccx ref ${ccx_ref} is not a release tag; using go install"
        retry_cmd 3 "go install ccx ${ccx_ref}" go_install_ccx "$ccx_ref" \
            || die "ccx go install failed"
    fi

    if ! install_ccx_skill "$ccx_ref"; then
        warn "ccx skill install failed at ref ${ccx_ref}; continuing with binary only"
    fi

    "$DEVA_HOME/.local/bin/ccx" --help >/dev/null 2>&1 || die "ccx verification failed"
    log "ccx installed"
}

# Cursor CLI is not on npm and its installer script offers no pin hook,
# but the download URL is deterministic. Fetch the tarball directly and
# lay it out the way the official installer does
# (~/.local/share/cursor-agent/versions/<version>/), then strip the write
# bit from the tree: the CLI schedules a silent self-update on startup
# that writes new versions and tmp dirs there -- updaters fight pins.
# Only the `cursor-agent` bin name is linked; the official installer also
# squats `agent`, which is too generic for a container with nine CLIs.
install_cursor_agent() {
    if [ -z "$CURSOR_CLI_VERSION" ]; then
        log "CURSOR_CLI_VERSION is empty; skipping the Cursor CLI"
        return 0
    fi

    ensure_safe_cwd
    mkdir -p "$DEVA_HOME/.local/bin"

    log "Installing Cursor CLI pinned to ${CURSOR_CLI_VERSION}"
    local arch
    case "$(uname -m)" in
    x86_64) arch="x64" ;;
    aarch64 | arm64) arch="arm64" ;;
    *) die "Unsupported architecture for cursor: $(uname -m)" ;;
    esac

    local tmp_dir versions_dir target url
    tmp_dir="$(mktemp -d)"
    versions_dir="$DEVA_HOME/.local/share/cursor-agent/versions"
    target="$versions_dir/${CURSOR_CLI_VERSION}"
    url="https://downloads.cursor.com/lab/${CURSOR_CLI_VERSION}/linux/${arch}/agent-cli-package.tar.gz"

    retry_cmd 3 "download cursor tarball" download_to "$url" "$tmp_dir/cursor.tar.gz" \
        || die "cursor download failed: $url"
    mkdir -p "$target"
    tar -xzf "$tmp_dir/cursor.tar.gz" -C "$target" --strip-components=1
    rm -rf "$tmp_dir"
    [ -x "$target/cursor-agent" ] || die "cursor tarball missing cursor-agent"

    ln -sf "$target/cursor-agent" "$DEVA_HOME/.local/bin/cursor-agent"
    chmod a-w "$versions_dir" "$DEVA_HOME/.local/share/cursor-agent"

    "$DEVA_HOME/.local/bin/cursor-agent" --version || die "cursor verification failed"
    log "cursor-agent installed"
}

# Antigravity CLI (agy) is one closed Go binary, not on npm. Each GitHub
# release carries a tarball per platform holding a single file,
# `antigravity`; the official installer (antigravity.google/cli/install.sh)
# saves it as `agy` and offers no pin hook, so fetch the pinned tarball
# directly. The glibc build, not the _musl one: the image is Ubuntu.
#
# The pin needs defending. agy's background updater replaces its own binary
# about 40s into the first session (measured: 1.5.13 -> 1.5.15, old binary
# left beside it as agy.<n>.old), and it has no off switch -- no env var, no
# settings key. What it does have is a guard: it resolves the binary's real
# directory and, when that is not writable, logs "is not fully accessible
# ... skipping update" and does nothing. So the binary lives in its own
# versioned directory with the write bit stripped (as cursor's does), behind
# a symlink at ~/.local/bin/agy. That path is also load-bearing: agy writes
# it into the antigravity-cli/bin/agentapi shim inside its home, so every
# container sharing that home must agree on it.
#
# AGY_VERSION is checked here, not at the top of the file: the Dockerfile
# declares it after the npm layer so a bump does not rebuild that layer.
install_agy() {
    : "${AGY_VERSION?AGY_VERSION is required (set it empty to build without agy)}"
    if [ -z "$AGY_VERSION" ]; then
        log "AGY_VERSION is empty; skipping the Antigravity CLI"
        return 0
    fi

    ensure_safe_cwd
    mkdir -p "$DEVA_HOME/.local/bin"

    # The rust image runs this on a base that may ship agy already; a second
    # copy of the same version would be 90 MB of layer for nothing.
    local link="$DEVA_HOME/.local/bin/agy"
    if [ "$(readlink "$link" 2>/dev/null)" = "$DEVA_HOME/.local/share/agy/${AGY_VERSION}/agy" ] \
        && [ "$("$link" --version 2>/dev/null)" = "$AGY_VERSION" ]; then
        log "agy ${AGY_VERSION} already installed"
        return 0
    fi

    log "Installing Antigravity CLI (agy) pinned to ${AGY_VERSION}"
    local arch
    case "$(uname -m)" in
    x86_64) arch="x64" ;;
    aarch64 | arm64) arch="arm64" ;;
    *) die "Unsupported architecture for agy: $(uname -m)" ;;
    esac

    local tmp_dir target url installed
    tmp_dir="$(mktemp -d)"
    target="$DEVA_HOME/.local/share/agy/${AGY_VERSION}"
    url="https://github.com/google-antigravity/antigravity-cli/releases/download/${AGY_VERSION}/agy_cli_linux_${arch}.tar.gz"

    retry_cmd 3 "download agy tarball" download_to "$url" "$tmp_dir/agy.tar.gz" \
        || die "agy download failed: $url"
    tar -xzf "$tmp_dir/agy.tar.gz" -C "$tmp_dir"
    [ -f "$tmp_dir/antigravity" ] || die "agy tarball missing the antigravity binary"
    mkdir -p "$target"
    chmod u+w "$target"   # a re-run meets the write bit stripped below
    install -m 555 "$tmp_dir/antigravity" "$target/agy"
    rm -rf "$tmp_dir"

    ln -sf "$target/agy" "$DEVA_HOME/.local/bin/agy"
    chmod a-w "$target"

    # The tag is the version, verbatim: a mismatch means the wrong asset.
    installed="$("$DEVA_HOME/.local/bin/agy" --version)" || die "agy verification failed"
    [ "$installed" = "$AGY_VERSION" ] \
        || die "agy reports version '$installed', expected '$AGY_VERSION'"
    log "agy installed"
}

# cctrace ships no prebuilt binaries; compile the standalone binary with bun.
# The compiled binary receives argv directly, so `cctrace -- <claude args>`
# works (bun's CLI would eat the leading "--").
install_cctrace() {
    ensure_safe_cwd
    mkdir -p "$DEVA_HOME/.local/bin"

    log "Installing cctrace pinned to ${CCTRACE_VERSION}"
    command -v bun >/dev/null 2>&1 || die "bun is required to build cctrace"

    local tmp_dir
    tmp_dir="$(mktemp -d)"
    (
        cd "$tmp_dir"
        retry_cmd 3 "npm pack cctrace" \
            npm pack "@thevibeworks/cctrace@${CCTRACE_VERSION}" \
            || die "npm pack @thevibeworks/cctrace failed"
        tar -xzf thevibeworks-cctrace-*.tgz
        cd package
        bun build --compile --outfile "$DEVA_HOME/.local/bin/cctrace" src/cli.ts
    )
    rm -rf "$tmp_dir"

    "$DEVA_HOME/.local/bin/cctrace" --help >/dev/null || die "cctrace verification failed"
    log "cctrace installed"
}

# DEVA_TOOLING_STAGE splits installs across Docker layers so fast-moving
# tools (cctrace, agy) can bump without busting the big npm layer.
main() {
    ensure_safe_cwd
    local stage="${DEVA_TOOLING_STAGE:-all}"
    log "Installing shared agent tooling into $DEVA_HOME (stage: $stage)"
    case "$stage" in
        agents)
            install_npm_agent_tooling
            install_cursor_agent
            install_ccx
            ;;
        agy)
            install_agy
            ;;
        cctrace)
            install_cctrace
            ;;
        all)
            install_npm_agent_tooling
            install_cursor_agent
            install_ccx
            install_agy
            install_cctrace
            ;;
        *)
            die "unknown DEVA_TOOLING_STAGE: $stage (agents|agy|cctrace|all)"
            ;;
    esac
}

main "$@"
