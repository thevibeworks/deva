# shellcheck shell=bash

# shellcheck disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/shared_auth.sh"

agent_prepare() {
    local -a args
    if [ $# -gt 0 ]; then
        args=("$@")
    else
        args=()
    fi

    parse_auth_args "claude" "${args[@]+"${args[@]}"}"
    AUTH_METHOD="$PARSED_AUTH_METHOD"
    local -a remaining_args=("${PARSED_REMAINING_ARGS[@]+"${PARSED_REMAINING_ARGS[@]}"}")

    # Detect --trace flag — only before the -- sentinel; after it, args
    # belong to the agent CLI verbatim (#427). First -- is stripped.
    local use_trace=false
    local seen_sep=false
    local -a claude_args=()

    if [ ${#remaining_args[@]} -gt 0 ]; then
        local i=0
        while [ $i -lt ${#remaining_args[@]} ]; do
            local arg="${remaining_args[$i]}"
            case "$arg" in
                --)
                    if [ "$seen_sep" = false ]; then
                        seen_sep=true
                    else
                        claude_args+=("$arg")
                    fi
                    ;;
                --trace)
                    if [ "$seen_sep" = true ]; then
                        claude_args+=("$arg")
                    else
                        use_trace=true
                    fi
                    ;;
                *)
                    claude_args+=("$arg")
                    ;;
            esac
            i=$((i + 1))
        done
    fi

    # Check if --dangerously-skip-permissions already in claude_args
    local has_dangerously=false
    for arg in "${claude_args[@]+"${claude_args[@]}"}"; do
        if [ "$arg" = "--dangerously-skip-permissions" ]; then
            has_dangerously=true
            break
        fi
    done

    if [ "$use_trace" = true ]; then
        # Use cctrace wrapper: captures everything by default,
        # claude args go after "--"
        # DEVA_TRACE=1 tells the entrypoint to install the cctrace MITM CA
        # into the container system trust store (#414)
        DOCKER_ARGS+=("-e" "DEVA_TRACE=1")
        DEVA_TRACE_ACTIVE=true
        mount_trace_store
        setup_trace_ui_port
        AGENT_COMMAND=("cctrace" "--no-open" "--port" "9317" "--")
        if [ "$has_dangerously" = false ]; then
            AGENT_COMMAND+=("--dangerously-skip-permissions")
        fi
        AGENT_COMMAND+=("${claude_args[@]+"${claude_args[@]}"}")
    else
        # Direct claude invocation
        AGENT_COMMAND=("claude")
        if [ "$has_dangerously" = false ]; then
            AGENT_COMMAND+=("--dangerously-skip-permissions")
        fi
        AGENT_COMMAND+=("${claude_args[@]+"${claude_args[@]}"}")
    fi

    setup_claude_auth "$AUTH_METHOD"
}

setup_claude_auth() {
    local method="$1"

    case "$method" in
        claude)
            AUTH_DETAILS="claude-app-oauth (~/.claude)"
            ;;
        api-key)
            if [ -n "${CLAUDE_CODE_OAUTH_TOKEN:-}" ]; then
                DOCKER_ARGS+=("-e" "CLAUDE_CODE_OAUTH_TOKEN=$CLAUDE_CODE_OAUTH_TOKEN")
                AUTH_DETAILS="oauth-token (CLAUDE_CODE_OAUTH_TOKEN)"
                echo "Using OAuth token from CLAUDE_CODE_OAUTH_TOKEN" >&2
            elif [ -n "${ANTHROPIC_AUTH_TOKEN:-}" ]; then
                DOCKER_ARGS+=("-e" "ANTHROPIC_AUTH_TOKEN=$ANTHROPIC_AUTH_TOKEN")
                AUTH_DETAILS="auth-token (ANTHROPIC_AUTH_TOKEN)"
                echo "Using auth token from ANTHROPIC_AUTH_TOKEN" >&2
            elif [ -n "${ANTHROPIC_API_KEY:-}" ] && is_oauth_token_pattern "$ANTHROPIC_API_KEY"; then
                DOCKER_ARGS+=("-e" "CLAUDE_CODE_OAUTH_TOKEN=$ANTHROPIC_API_KEY")
                AUTH_DETAILS="oauth-token (auto-detected from ANTHROPIC_API_KEY)"
                echo "Detected OAuth token in ANTHROPIC_API_KEY, using as CLAUDE_CODE_OAUTH_TOKEN" >&2
            elif [ -n "${ANTHROPIC_API_KEY:-}" ]; then
                DOCKER_ARGS+=("-e" "ANTHROPIC_API_KEY=$ANTHROPIC_API_KEY")
                AUTH_DETAILS="api-key (ANTHROPIC_API_KEY)"
            else
                auth_error "No API key found for --auth-with api-key" \
                           "Set: export ANTHROPIC_API_KEY=sk-ant-..., export ANTHROPIC_AUTH_TOKEN=token, or export CLAUDE_CODE_OAUTH_TOKEN=sk-ant-oat01-..."
            fi
            if [ -n "${ANTHROPIC_BASE_URL:-}" ]; then
                DOCKER_ARGS+=("-e" "ANTHROPIC_BASE_URL=$ANTHROPIC_BASE_URL")
            fi
            ;;
        copilot)
            validate_github_token || auth_error "No GitHub token found for copilot auth" \
                                                "Run: copilot-api auth, or set GH_TOKEN=\$(gh auth token)"
            if [ "${DRY_RUN:-false}" = true ]; then
                echo "Skipping copilot proxy start during --dry-run" >&2
            else
                start_copilot_proxy
            fi

            AUTH_DETAILS="github-copilot (proxy port $COPILOT_PROXY_PORT)"
            DOCKER_ARGS+=("-e" "ANTHROPIC_BASE_URL=http://$COPILOT_HOST_MAPPING:$COPILOT_PROXY_PORT")
            DOCKER_ARGS+=("-e" "ANTHROPIC_API_KEY=dummy")

            if [ "${DRY_RUN:-false}" != true ] && { [ -z "${ANTHROPIC_MODEL:-}" ] || [ -z "${ANTHROPIC_SMALL_FAST_MODEL:-}" ]; }; then
                local models
                models=$(pick_copilot_models "http://$COPILOT_LOCALHOST_MAPPING:$COPILOT_PROXY_PORT")
                local main_model="${models%% *}"
                local fast_model="${models#* }"

                [ -z "${ANTHROPIC_MODEL:-}" ] && DOCKER_ARGS+=("-e" "ANTHROPIC_MODEL=$main_model")
                [ -z "${ANTHROPIC_SMALL_FAST_MODEL:-}" ] && DOCKER_ARGS+=("-e" "ANTHROPIC_SMALL_FAST_MODEL=$fast_model")
            fi

            local no_proxy="$COPILOT_HOST_MAPPING,$COPILOT_LOCALHOST_MAPPING,127.0.0.1"
            DOCKER_ARGS+=("-e" "NO_PROXY=${NO_PROXY:+$NO_PROXY,}$no_proxy")
            DOCKER_ARGS+=("-e" "no_grpc_proxy=${NO_GRPC_PROXY:+$NO_GRPC_PROXY,}$no_proxy")
            ;;
        oat)
            if [ -z "${CLAUDE_CODE_OAUTH_TOKEN:-}" ]; then
                auth_error "CLAUDE_CODE_OAUTH_TOKEN not set for --auth-with oat" \
                           "Set: export CLAUDE_CODE_OAUTH_TOKEN=your_token"
            fi
            AUTH_DETAILS="oauth-token (CLAUDE_CODE_OAUTH_TOKEN)"
            DOCKER_ARGS+=("-e" "CLAUDE_CODE_OAUTH_TOKEN=$CLAUDE_CODE_OAUTH_TOKEN")
            if [ -n "${ANTHROPIC_BASE_URL:-}" ]; then
                DOCKER_ARGS+=("-e" "ANTHROPIC_BASE_URL=$ANTHROPIC_BASE_URL")
            fi
            ;;
        bedrock)
            AUTH_DETAILS="aws-bedrock (region: ${AWS_REGION:-default})"
            DOCKER_ARGS+=("-e" "CLAUDE_CODE_USE_BEDROCK=1")
            if [ -d "$HOME/.aws" ]; then
                DOCKER_ARGS+=("-v" "$HOME/.aws:/home/deva/.aws:ro")
            fi
            if [ -n "${AWS_ACCESS_KEY_ID:-}" ]; then
                DOCKER_ARGS+=("-e" "AWS_ACCESS_KEY_ID=$AWS_ACCESS_KEY_ID")
            fi
            if [ -n "${AWS_SECRET_ACCESS_KEY:-}" ]; then
                DOCKER_ARGS+=("-e" "AWS_SECRET_ACCESS_KEY=$AWS_SECRET_ACCESS_KEY")
            fi
            if [ -n "${AWS_SESSION_TOKEN:-}" ]; then
                DOCKER_ARGS+=("-e" "AWS_SESSION_TOKEN=$AWS_SESSION_TOKEN")
            fi
            if [ -n "${AWS_REGION:-}" ]; then
                DOCKER_ARGS+=("-e" "AWS_REGION=$AWS_REGION")
            fi
            ;;
        vertex)
            AUTH_DETAILS="google-vertex (gcloud)"
            DOCKER_ARGS+=("-e" "CLAUDE_CODE_USE_VERTEX=1")
            if [ -d "$HOME/.config/gcloud" ]; then
                DOCKER_ARGS+=("-v" "$HOME/.config/gcloud:/home/deva/.config/gcloud:ro")
            fi
            if [ -n "${GOOGLE_APPLICATION_CREDENTIALS:-}" ] && [ -f "$GOOGLE_APPLICATION_CREDENTIALS" ]; then
                DOCKER_ARGS+=("-v" "$GOOGLE_APPLICATION_CREDENTIALS:$GOOGLE_APPLICATION_CREDENTIALS:ro")
                DOCKER_ARGS+=("-e" "GOOGLE_APPLICATION_CREDENTIALS=$GOOGLE_APPLICATION_CREDENTIALS")
            fi
            ;;
        credentials-file)
            if [ -z "${CUSTOM_CREDENTIALS_FILE:-}" ]; then
                auth_error "CUSTOM_CREDENTIALS_FILE not set for credentials-file auth"
            fi
            if [ "$AUTH_PROVISION_MODE" = true ]; then
                mkdir -p "$(dirname "$CUSTOM_CREDENTIALS_FILE")"
                printf '{}' > "$CUSTOM_CREDENTIALS_FILE"
                chmod 600 "$CUSTOM_CREDENTIALS_FILE"
                AUTH_DETAILS="credentials-file (provisioning: $CUSTOM_CREDENTIALS_FILE)"
                echo "Provisioning credentials: log in via the TUI to populate $CUSTOM_CREDENTIALS_FILE" >&2
            else
                AUTH_DETAILS="credentials-file ($CUSTOM_CREDENTIALS_FILE)"
                echo "Using custom credentials: $CUSTOM_CREDENTIALS_FILE -> /home/deva/.claude/.credentials.json" >&2
            fi
            DOCKER_ARGS+=("-v" "$CUSTOM_CREDENTIALS_FILE:/home/deva/.claude/.credentials.json")
            ;;
        *)
            auth_error "auth method '$method' not implemented"
            ;;
    esac
}
