# shellcheck shell=bash

# shellcheck disable=SC2034
readonly COPILOT_DEFAULT_PORT="4141"
# shellcheck disable=SC2034
readonly COPILOT_HOST_MAPPING="host.docker.internal"
# shellcheck disable=SC2034
readonly COPILOT_LOCALHOST_MAPPING="localhost"
readonly COPILOT_LOG_FILE="/tmp/deva-auth-copilot-api.log"
readonly COPILOT_CACHE_TTL=300

COPILOT_MODELS_CACHE=""
COPILOT_CACHE_TIME=0

auth_error() {
    echo "error: $1" >&2
    [ -n "${2:-}" ] && echo "hint: $2" >&2
    exit 1
}

debug_log() {
    if [ "${DEVA_DEBUG:-}" = "true" ]; then
        echo "DEBUG: $*" >&2
    fi
}

validate_port() {
    local port="$1"
    [[ "$port" =~ ^[0-9]+$ ]] && [ "$port" -ge 1024 ] && [ "$port" -le 65535 ]
}

validate_url() {
    local url="$1"
    [[ "$url" =~ ^https?://[a-zA-Z0-9.-]+(:[0-9]+)?(/.*)?$ ]]
}

validate_env_name() {
    [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]
}

validate_github_token() {
    [ -f "$HOME/.local/share/copilot-api/github_token" ] || [ -n "${GH_TOKEN:-}" ] || [ -n "${GITHUB_TOKEN:-}" ]
}

validate_anthropic_key() {
    [ -n "${ANTHROPIC_API_KEY:-}" ] || [ -n "${ANTHROPIC_AUTH_TOKEN:-}" ] || [ -n "${CLAUDE_CODE_OAUTH_TOKEN:-}" ]
}

validate_openai_key() {
    [ -n "${OPENAI_API_KEY:-}" ]
}

is_oauth_token_pattern() {
    local key="$1"
    [[ "$key" == sk-ant-oat01-* ]]
}

COPILOT_PROXY_PID=""
COPILOT_PROXY_PORT="$COPILOT_DEFAULT_PORT"

is_process_alive() {
    local pid="$1"
    [ -n "$pid" ] || return 1
    if ! kill -0 "$pid" 2>/dev/null; then
        return 1
    fi
    ps -p "$pid" -o args= 2>/dev/null | grep -q "copilot-api"
}

start_copilot_proxy() {
    if is_process_alive "$COPILOT_PROXY_PID"; then
        echo "GitHub Copilot proxy already running (PID $COPILOT_PROXY_PID)"
        return 0
    fi

    if curl -s -f "http://localhost:$COPILOT_PROXY_PORT/" >/dev/null 2>&1; then
        echo "GitHub Copilot proxy already running on port $COPILOT_PROXY_PORT"
        return 0
    fi

    validate_github_token || auth_error "No GitHub token found for copilot auth" \
                                        "Run: copilot-api auth, or set GH_TOKEN=\$(gh auth token)"

    local cmd=(copilot-api start --port "$COPILOT_PROXY_PORT")
    if [ -f "$HOME/.local/share/copilot-api/github_token" ]; then
        echo "Using saved GitHub token from copilot-api"
    elif [ -n "${GH_TOKEN:-${GITHUB_TOKEN}}" ]; then
        echo "Using provided GitHub token"
        cmd+=(--github-token "${GH_TOKEN:-${GITHUB_TOKEN}}")
    fi

    debug_log "Starting GitHub Copilot API proxy on port $COPILOT_PROXY_PORT"
    echo "Starting GitHub Copilot API proxy..."
    echo "Proxy logs: $COPILOT_LOG_FILE"
    "${cmd[@]}" >>"$COPILOT_LOG_FILE" 2>&1 &
    COPILOT_PROXY_PID=$!

    local timeout="${COPILOT_PROXY_TIMEOUT:-30}"
    local attempt=0
    local backoff=0.1
    while [ "$attempt" -lt "$timeout" ]; do
        if curl -s -f "http://localhost:$COPILOT_PROXY_PORT/" >/dev/null 2>&1; then
            echo "✓ GitHub Copilot proxy ready on port $COPILOT_PROXY_PORT"
            return 0
        fi
        sleep "$backoff"
        attempt=$((attempt + 1))
        [ "$backoff" = "0.1" ] && backoff=0.2 || [ "$backoff" = "0.2" ] && backoff=0.5 || [ "$backoff" = "0.5" ] && backoff=1
    done

    echo "Last 20 lines from proxy log:" >&2
    tail -20 "$COPILOT_LOG_FILE" >&2
    auth_error "Copilot proxy failed to start after ${timeout}s" \
               "Check logs: $COPILOT_LOG_FILE"
}

stop_copilot_proxy() {
    if [ -n "$COPILOT_PROXY_PID" ]; then
        echo "Stopping Copilot proxy (PID $COPILOT_PROXY_PID)"
        kill "$COPILOT_PROXY_PID" 2>/dev/null || true
        COPILOT_PROXY_PID=""
    fi
}

pick_best_model() {
    local model_type="$1"
    local available_models="$2"
    local preferences=""

    case "$model_type" in
        main)
            preferences="claude-opus-4.1:100 claude-opus-4:90 claude-sonnet-4:80 gpt-5:70 gpt-4o:60"
            ;;
        fast)
            preferences="o3-mini-2025-01-31:100 o3-mini:90 gpt-4o-mini:80 gpt-5-mini:70 gpt-4o:60"
            ;;
        *)
            debug_log "Unknown model type: $model_type"
            return 1
            ;;
    esac

    local best_model=""
    local best_score=0

    local pref
    for pref in $preferences; do
        local model="${pref%:*}"
        local score="${pref#*:}"

        if echo "$available_models" | grep -q "^$model$"; then
            if [ "$score" -gt "$best_score" ]; then
                best_model="$model"
                best_score="$score"
            fi
        fi
    done

    echo "$best_model"
}

pick_copilot_models() {
    local base_url="${1:-http://$COPILOT_LOCALHOST_MAPPING:$COPILOT_PROXY_PORT}"
    local current_time
    current_time=$(date +%s)

    if [ -n "$COPILOT_MODELS_CACHE" ] && [ $((current_time - COPILOT_CACHE_TIME)) -lt $COPILOT_CACHE_TTL ]; then
        debug_log "Using cached model selection: $COPILOT_MODELS_CACHE"
        echo "$COPILOT_MODELS_CACHE"
        return 0
    fi

    debug_log "Cache miss, fetching models from $base_url"
    local models_json=""

    if command -v curl >/dev/null 2>&1; then
        models_json=$(curl -fsS --max-time 2 "$base_url/v1/models" 2>/dev/null || true)
    fi

    local main_model=""
    local fast_model=""

    if [ -n "$models_json" ] && command -v jq >/dev/null 2>&1; then
        local all_models
        all_models=$(echo "$models_json" | jq -r '.data[].id' 2>/dev/null || true)

        if [ -n "$all_models" ]; then
            debug_log "Available models: $(echo "$all_models" | tr '\n' ' ')"
            main_model=$(pick_best_model "main" "$all_models")
            fast_model=$(pick_best_model "fast" "$all_models")
        fi
    fi

    main_model="${main_model:-claude-sonnet-4}"
    fast_model="${fast_model:-o3-mini-2025-01-31}"

    COPILOT_MODELS_CACHE="$main_model $fast_model"
    COPILOT_CACHE_TIME="$current_time"

    debug_log "Selected and cached models: main=$main_model fast=$fast_model"
    echo "$main_model $fast_model"
}

convert_claude_model_alias() {
    case "$1" in
        sonnet-4) echo "claude-sonnet-4" ;;
        opus-4) echo "claude-opus-4" ;;
        opus-4.1) echo "claude-opus-4.1" ;;
        *) echo "$1" ;;
    esac
}

convert_openai_model_alias() {
    case "$1" in
        gpt-5-codex) echo "gpt-5-codex" ;;
        gpt-5) echo "gpt-5" ;;
        4o) echo "gpt-4o" ;;
        4o-mini) echo "gpt-4o-mini" ;;
        o3-mini) echo "o3-mini" ;;
        *) echo "$1" ;;
    esac
}

is_file_path() {
    local arg="$1"
    [[ "$arg" == /* ]] || [[ "$arg" == ~* ]] || [[ "$arg" == ./* ]] || [[ "$arg" == ../* ]] || [[ "$arg" == *.json ]]
}

# Detect and strip a --trace flag — only before the -- sentinel; after it,
# args belong to the agent CLI verbatim (#427). First -- is stripped.
# Sets TRACE_FLAG_PRESENT (true/false) and TRACE_FILTERED_ARGS.
# Shared by the agents whose only deva-side flag is --trace (codex, grok,
# kimi); claude.sh scans more flags and keeps its own loop.
TRACE_FLAG_PRESENT=false
TRACE_FILTERED_ARGS=()
filter_trace_flag() {
    TRACE_FLAG_PRESENT=false
    TRACE_FILTERED_ARGS=()
    local seen_sep=false
    local arg
    for arg in "$@"; do
        if [ "$arg" = "--" ] && [ "$seen_sep" = false ]; then
            seen_sep=true
        elif [ "$arg" = "--trace" ] && [ "$seen_sep" = false ]; then
            TRACE_FLAG_PRESENT=true
        else
            TRACE_FILTERED_ARGS+=("$arg")
        fi
    done
}

# Publish the cctrace live UI to the host loopback so the browser can reach
# it. cctrace is pinned to container port 9317 via --port (its 0.36+ default
# moved to 8722; 9317 keeps existing containers' mappings valid). Host side:
# probe a free port from 9317 so concurrent traced containers land on
# predictable neighbors (#425). DEVA_TRACE_URL overrides the announced URL.
DEVA_TRACE_UI_URL=""

# Host networking makes -p a docker no-op and `docker port` permanently
# empty — the container binds the host loopback directly, so the UI lives
# at cctrace's pinned port with no publish at all.
_trace_host_network_args() {
    local joined=" ${DOCKER_ARGS[*]+"${DOCKER_ARGS[*]}"} ${EXTRA_DOCKER_ARGS[*]+"${EXTRA_DOCKER_ARGS[*]}"} "
    case "$joined" in
        *" --net host "* | *" --network host "* | *" --net=host "* | *" --network=host "*) return 0 ;;
    esac
    return 1
}

# Resolve the announced/exported UI URL for a host-reachable port:
# explicit DEVA_TRACE_URL, else http://127.0.0.1:<port>. (cctrace dropped
# its portless route in 0.41; the named https://cctrace.localhost URL is
# gone, and a loopback URL with the port is what every consumer — the
# browser opener, the in-container statusline chip — can reach and read.
# 127.0.0.1, not localhost: the publish below binds IPv4 loopback only.)
_trace_resolve_ui_url() {
    local port="$1"
    printf '%s' "${DEVA_TRACE_URL:-http://127.0.0.1:${port}}"
}

# Mount the host's cctrace store, so a traced run outlives its container and
# `cctrace view` finds it on the host or in the next container. Since 0.41
# cctrace writes there, no longer to ./.cctrace in the workspace; unmounted,
# --rm deletes the trace (#566). A user mount at the same target wins.
mount_trace_store() {
    local ctr_dir=/home/deva/.local/share/cctrace
    user_volumes_declares_target "$ctr_dir" && return 0
    local host_dir="${CCTRACE_DATA_DIR:-$HOME/.local/share/cctrace}"
    if [ "${DRY_RUN:-false}" != true ] && ! mkdir -p "$host_dir"; then
        echo "warning: cannot create $host_dir; this trace will be lost with the container" >&2
        return 0
    fi
    DOCKER_ARGS+=("-v" "${host_dir}:${ctr_dir}")
    # Part of the container's identity: a persistent container with another
    # store, or from before this mount existed, must not be reattached.
    DEVA_TRACE_STORE_HOST="$host_dir"
}

setup_trace_ui_port() {
    if _trace_host_network_args; then
        DEVA_TRACE_UI_URL="$(_trace_resolve_ui_url 9317)"
        DOCKER_ARGS+=("-e" "DEVA_TRACE_UI_URL=${DEVA_TRACE_UI_URL}")
        return 0
    fi

    # No env PORT honoring: that was the portless-style hook (cctrace
    # dropped it too), and a stray PORT in the shell would hijack the publish.
    local free_port=""
    local port=9317
    local tries=0
    while [ "$tries" -lt 12 ]; do
        if ! (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
            free_port="$port"
            break
        fi
        port=$((port + 1))
        tries=$((tries + 1))
    done

    if [ -z "$free_port" ]; then
        echo "warning: no free host port in 9317-9328; trace UI will not be reachable from the host" >&2
        return 0
    fi

    DOCKER_ARGS+=("-p" "127.0.0.1:${free_port}:9317")
    DEVA_TRACE_UI_URL="$(_trace_resolve_ui_url "$free_port")"
    # Host-reachable URL for in-container tooling (statusline trace chip):
    # the container-side CCTRACE_SERVER_PORT is not the port the host
    # browser can reach, this is.
    DOCKER_ARGS+=("-e" "DEVA_TRACE_UI_URL=${DEVA_TRACE_UI_URL}")
}

# Print the trace UI URL before the TUI takes the screen, and open the host
# browser the moment the UI answers. "new" trusts DEVA_TRACE_UI_URL (the
# container doesn't exist yet); "existing" asks docker for the live mapping.
announce_trace_ui() {
    [ "${DEVA_TRACE_ACTIVE:-false}" = true ] || return 0
    [ "${DRY_RUN:-false}" = true ] && return 0

    local url="$DEVA_TRACE_UI_URL"
    if [ "${1:-new}" = "existing" ]; then
        # Host-network containers never have port mappings — the UI binds
        # the host loopback directly at the pinned cctrace port.
        local netmode
        netmode=$(docker inspect -f '{{.HostConfig.NetworkMode}}' "$CONTAINER_NAME" 2>/dev/null || true)
        if [ "$netmode" = "host" ]; then
            url="$(_trace_resolve_ui_url 9317)"
        else
            # docker port exits non-zero for unpublished mappings; under
            # set -euo pipefail that must not kill the launch.
            local mapping
            mapping=$(docker port "$CONTAINER_NAME" 9317/tcp 2>/dev/null | head -1 || true)
            if [ -z "$mapping" ]; then
                echo "warning: trace UI not reachable — $CONTAINER_NAME was created without the trace port; recreate it (deva rm $CONTAINER_NAME) or use --rm" >&2
                DEVA_TRACE_UI_URL=""  # don't hand a dead URL to in-container tooling
                return 0
            fi
            url="$(_trace_resolve_ui_url "${mapping##*:}")"
        fi
        # Live value wins over the create-time guess; the exec env carries
        # it to in-container tooling (statusline trace chip).
        DEVA_TRACE_UI_URL="$url"
    fi
    [ -n "$url" ] || return 0

    echo "Trace UI: $url (live once the agent starts)" >&2
    maybe_open_trace_ui "$url"
}

# Poll-then-open in the background: the browser opens exactly when the UI
# is up, never against a connection-refused page. DEVA_TRACE_OPEN=0 disables.
maybe_open_trace_ui() {
    local url="$1"
    [ "${DEVA_TRACE_OPEN:-1}" = "1" ] || return 0

    local opener=""
    if command -v open >/dev/null 2>&1; then
        opener="open"
    elif command -v xdg-open >/dev/null 2>&1; then
        opener="xdg-open"
    fi
    [ -n "$opener" ] || return 0

    (
        local i=0
        while [ "$i" -lt 60 ]; do
            # -k: a DEVA_TRACE_URL override may be https with a local CA;
            # this is a loopback readiness probe, not a trust decision.
            if curl -skf -o /dev/null --max-time 1 "$url/" 2>/dev/null; then
                "$opener" "$url" >/dev/null 2>&1 || true
                exit 0
            fi
            sleep 0.5
            i=$((i + 1))
        done
    ) >/dev/null 2>&1 &
}

AUTH_PROVISION_MODE=false

expand_auth_file_tilde() {
    local path="$1"
    if [[ "$path" == ~* ]]; then
        path="${path/#\~/$HOME}"
    fi
    printf '%s' "$path"
}

resolve_absolute_path() {
    local path="$1"
    if [[ "$path" == /* ]]; then
        printf '%s' "$path"
    else
        printf '%s/%s' "$(cd "$(dirname "$path")" && pwd)" "$(basename "$path")"
    fi
}

# Bare credential names (no slash) live in the agent config home — the store.
# Explicit --config-home root layouts clear CONFIG_HOME and set CONFIG_ROOT
# (deva.sh), so honor the root before falling back to the XDG default.
auth_store_dir() {
    if [ -n "${CONFIG_HOME:-}" ]; then
        printf '%s' "$CONFIG_HOME"
    elif [ -n "${CONFIG_ROOT:-}" ]; then
        printf '%s/%s' "$CONFIG_ROOT" "${ACTIVE_AGENT:-claude}"
    elif command -v default_config_home_for_agent >/dev/null 2>&1; then
        default_config_home_for_agent "${ACTIVE_AGENT:-claude}"
    else
        printf '%s/deva/%s' "${XDG_CONFIG_HOME:-$HOME/.config}" "${ACTIVE_AGENT:-claude}"
    fi
}

expand_and_validate_file() {
    local path
    path="$(expand_auth_file_tilde "$1")"

    # Bare name: CWD first (compat), then the store; provision lands in the store.
    if [[ "$path" != */* ]]; then
        if [ -f "$path" ]; then
            resolve_absolute_path "$path"
            return
        fi
        path="$(auth_store_dir)/$path"
    fi

    if [ -f "$path" ]; then
        resolve_absolute_path "$path"
        return
    fi

    # File missing — attempt provision mode
    local dir
    dir="$(dirname "$path")"
    if [[ "$1" == */* ]] && [ ! -d "$dir" ]; then
        auth_error "Credentials file not found: $path" \
                   "Parent directory does not exist: $dir"
    fi

    if [ ! -t 0 ]; then
        auth_error "Credentials file not found: $path" \
                   "Run interactively to provision via TUI login"
    fi

    printf 'Credentials file not found: %s\n' "$path" >&2
    printf 'Create it via TUI login? [y/N] ' >&2
    local reply
    read -r reply
    case "$reply" in
        y | Y | yes | YES) ;;
        *) auth_error "Aborted: credentials file not found" ;;
    esac

    AUTH_PROVISION_MODE=true
    resolve_absolute_path "$path"
}

finish_auth_provision() {
    [ "$AUTH_PROVISION_MODE" = true ] || return 0
    [ "${DRY_RUN:-false}" = true ] && return 0
    local f="${CUSTOM_CREDENTIALS_FILE:-}"
    [ -n "$f" ] || return 0

    local ok=false
    if [ -s "$f" ]; then
        if command -v jq >/dev/null 2>&1; then
            jq -e '.claudeAiOauth.accessToken' "$f" >/dev/null 2>&1 && ok=true
        else
            grep -q '"accessToken"' "$f" 2>/dev/null && ok=true
        fi
    fi

    if [ "$ok" = true ]; then
        chmod 600 "$f" 2>/dev/null || true
        echo "" >&2
        echo "Credentials captured: $f" >&2
        if command -v jq >/dev/null 2>&1; then
            local sub expires_ms now_s days
            sub=$(jq -r '.claudeAiOauth.subscriptionType // "unknown"' "$f" 2>/dev/null)
            expires_ms=$(jq -r '.claudeAiOauth.expiresAt // 0' "$f" 2>/dev/null)
            now_s=$(date +%s)
            if [ "$expires_ms" -gt 0 ] 2>/dev/null; then
                days=$(( (expires_ms / 1000 - now_s) / 86400 ))
                echo "  subscription: $sub, expires in ~${days}d" >&2
            else
                echo "  subscription: $sub" >&2
            fi
        fi
        echo "Reuse: deva claude --auth-with $f" >&2
    else
        rm -f "$f"
        echo "warning: no credentials captured; removed placeholder $f" >&2
    fi
}

parse_auth_args() {
    local agent_name="$1"
    shift
    local -a args=("$@")
    local -a supported_methods

    case "$agent_name" in
        claude)
            supported_methods=(claude oat api-key bedrock vertex copilot)
            ;;
        codex)
            supported_methods=(chatgpt api-key copilot)
            ;;
        gemini)
            supported_methods=(oauth api-key gemini-api-key vertex compute-adc gemini-app-oauth)
            ;;
        grok)
            supported_methods=(oauth api-key)
            ;;
        kimi)
            supported_methods=(oauth api-key)
            ;;
        opencode)
            supported_methods=(oauth api-key)
            ;;
        pi)
            supported_methods=(oauth api-key)
            ;;
        dsh)
            supported_methods=(credentials api-key)
            ;;
        cursor)
            supported_methods=(oauth api-key)
            ;;
        *)
            auth_error "Unknown agent: $agent_name"
            ;;
    esac

    local auth_method=""
    local -a remaining_args=()
    local i=0
    local seen_sep=false

    while [ $i -lt ${#args[@]} ]; do
        case "${args[$i]}" in
            --)
                # First -- is the deva sentinel; keep it for downstream
                # flag scanners (#427). Later --s pass through as-is.
                seen_sep=true
                remaining_args+=("${args[$i]}")
                i=$((i + 1))
                ;;
            --auth-with)
                if [ "$seen_sep" = true ]; then
                    remaining_args+=("${args[$i]}")
                    i=$((i + 1))
                    continue
                fi
                if [ $((i + 1)) -ge ${#args[@]} ]; then
                    auth_error "--auth-with requires a method or file path"
                fi
                auth_method="${args[$((i + 1))]}"

                if is_file_path "$auth_method"; then
                    CUSTOM_CREDENTIALS_FILE=$(expand_and_validate_file "$auth_method")
                    auth_method="credentials-file"
                else
                    local method_supported=false
                    local method
                    for method in "${supported_methods[@]}"; do
                        if [ "$method" = "$auth_method" ]; then
                            method_supported=true
                            break
                        fi
                    done

                    if [ "$method_supported" = false ]; then
                        local supported_list
                        supported_list=$(IFS=', '; echo "${supported_methods[*]}")
                        auth_error "$agent_name agent doesn't support auth method '$auth_method'" \
                                   "Supported: $supported_list, or provide a credentials file path"
                    fi
                fi

                i=$((i + 2))
                ;;
            *)
                remaining_args+=("${args[$i]}")
                i=$((i + 1))
                ;;
        esac
    done

    if [ -z "$auth_method" ]; then
        case "$agent_name" in
            claude) auth_method="claude" ;;
            codex) auth_method="chatgpt" ;;
            gemini) auth_method="oauth" ;;
            grok) auth_method="oauth" ;;
            kimi) auth_method="oauth" ;;
            opencode) auth_method="oauth" ;;
            pi) auth_method="oauth" ;;
            dsh) auth_method="credentials" ;;
            cursor) auth_method="oauth" ;;
        esac
    fi

    PARSED_AUTH_METHOD="$auth_method"
    PARSED_REMAINING_ARGS=("${remaining_args[@]+"${remaining_args[@]}"}")
}
