# Development Logs & WIPs
- Prepend new entries with:
  ```markdown
  # [YYYY-MM-DD] Dev Log: <Subject>
  - Why: <one-line reason>
  - What: <brief list of changes>
  - Result: <outcome/impact>
  ```
- Prepend new WIP within the `# WIP` section.
  - use `- [ ]` for tasks, `- [x]` for completed items.
- We write or explain to the damn point. Be clear, be super concise - no fluff, no hand-holding, no repeating.
- Be specific about what was done, why it was done, and any important context.
- Minimal markdown markers, no unnecessary formatting, minimal emojis.
- Reference issue numbers in the format `#<issue-number>` for easy linking.

# [2026-12-10] Dev Log: herdr plugin #576
- Why: herdr (55k stars) is where many deva agents get watched, and it falls apart at fleet size: creation-order sidebar, every catch-all project labelled WIP, an agent list that reorders every turn, and no way for a containerized agent to see the fleet. Upstream declined the organizing features (herdr#6059 sub-groups, #3366 keyboard reorder, #1327 last workspace) and runtime isolation (#6241, "an external sandbox"). That gap is deva's.
- What: herdr/deva-herdr, one POSIX sh CLI (ls, sync, names, order, agents, publish) grown from the lroolle/tmux2herdr scripts; herdr/herdr-plugin.toml hooks it to server start, workspace create, agent detect/status, pane close, focus (names only). order = sort by the agent's dir with "/" mapped to \u0001 so a directory's subtree is contiguous, applied as one workspace.move_block with every id. agents = agent.view.set [attention desc, workspace_order, tab_order, pane_order]. publish writes fleet.txt/fleet.json atomically for an opt-in :ro mount. Runs serialize on one mkdir lock; a run that finds its own kind waiting exits.
- Result: scripts/test-herdr.sh 52/52 in CI. Live on herdr 0.9.5: one sync renamed 4 and moved 6 of 7 workspaces in one call, rerun was a no-op; restart re-applied the view; a deva-uid container read fleet.txt through a :ro dir mount, saw a republish, could not write. Traps pinned: a new pane reports the server's own cwd for ~0.5s, so the created hook waits 2s; the view label overwrites the "agents" header past ~16 chars; agent.list ignores the view; linking a plugin from a container-writable checkout is host code execution, so docs say install, never link. An independent review before the first push found real holes, all fixed with tests that fail on the old code: publish wrote through a guessable temp name (a symlink planted there, given a writable fleet dir, was host code execution via a shell rc) -> mktemp + refuse symlinks/dirs; age-based stale locks let two runs overlap and a dead waiter swallow events -> pid symlink locks in private state, stale only when the pid is gone; pane cwd is whatever the pane prints (OSC 7) -> foreground_cwd; `herdr workspace rename` parses --session= anywhere in argv, so a directory could stop sync -> rename over the socket, sync steps isolated; control chars and title length capped in everything published or printed. A second review pass caught two of those fixes short: mktemp inside the published dir still left a create-then-write window (temps now live in a private sibling, only renamed in), and the mv-away lock takeover could still let a third run in (now one reaper per dead pid, locks never moved, holders must still be deva-herdr). Both have deterministic tests -- a jq wrapper that swaps the temp file mid-publish, a fake readlink that opens the exact interleaving -- because a stress loop could not tell old from new on this box. No launcher change: the mount is the contract, bash/bun parity untouched.

# [2026-08-13] Dev Log: cursor as the 9th agent #557
- Why: most-requested absentee (#557). Fits the deva model exactly; the only hard part was pinning a CLI whose installer has no version hook.
- What: agents/cursor.sh (oauth keeps state in config-home only, api-key passes CURSOR_API_KEY env-only + blank-overlays .config/cursor/auth.json), install_cursor_agent in install-agent-tooling.sh (deterministic tarball URL downloads.cursor.com/lab/<ver>/linux/<arch>, installer-style layout, then chmod a-w the versions tree to starve the silent startup self-updater), new cursor-installer type in release-utils/update-version-pins (latest = parse the installer script; date = the version's own YYYY.MM.DD prefix), CURSOR_CLI_VERSION=2026.08.11-e8db854 through the full pin plumbing, deva.sh registration, scripts/test-cursor-auth.sh (16 asserts).
- Result: 9 agents. Decisions worth remembering: no host ~/.cursor autolink ever — that's the IDE's state dir, not a CLI home, and mac CLI auth lives in the keychain so the mount carries nothing portable; only the cursor-agent bin is linked (installer also squats `agent`, too generic here); Linux auth quirk pinned in a comment — auth.json goes to .config/cursor even when cli-config lands in .cursor. test-install-agent-tooling now fakes the cursor tarball via the curl stub. --trace deferred (no cctrace cursor profile).

# [2026-08-13] Dev Log: dsh as the 8th agent #556
- Why: DeepSeek shipped its official harness (deepseek-ai/deepseek-harness) on launch day; developer preview with promised breaking changes is exactly what a container posture is for.
- What: agents/dsh.sh (default `credentials` mounts ~/.dsh rw; api-key passes DEEPSEEK_API_KEY, mounts nothing — dsh resolves env BEFORE .credentials.yaml, reverse of pi, so no blank overlay and host-key scrub matters in credentials mode), deva.sh registration (auth tag, dsh_version label, mounts, autolink ~/.dsh, status, env scrub), DSH_PERMISSION_MODE=danger-full-access + DSH_HOME pinned at launch, image pin DSH_VERSION=0.1.0-rc.6 through versions.env/Makefile/scripts/CI, scripts/test-dsh-auth.sh (13 asserts). Traps dodged: DSH_HOME default is ~/.dsh not `~/n` (issue text was a docs misread); DSH_* is scrubbed from project-discovered env by dsh itself, so the permission mode must ride the invoking env — which deva's -e injection is; no updater exists, nothing to neutralize.
- Result: 8 agents. test-dsh-auth 13/13, existing auth suites green. Skills interop (~/.agents/skills) works with the wiring claude already has. --trace deferred (no cctrace dsh profile); plugins surface held back on purpose.

# [2026-08-12] Dev Log: layered help #554
- Why: the help surface was one 130-line wall; `ps --help` printed the same wall; cloak VNC passwords sat next to -v. First shot of the framework-vnext wrapper-UX track (W1).
- What: usage() split into a 43-line summary + usage_full() (`help all`) + usage_command() per management command. Routing rides the existing PRE_ARGS scan: help tokens set HELP_REQUESTED instead of exiting, so the same pass that sees --help already knows MANAGEMENT_MODE — `help ps`, `--help ps`, `ps --help` all converge; `all` only counts after a help token so it stays a free word otherwise. tmux untouched (dispatches before the scan); launch help stays global; sentinel passthrough proven untouched by dry-run assert.
- Result: scripts/test-help-surface.sh 24/24, wired into CI Basic Tests. Port follows with a fixture re-pin (its serve.ts even has per-command help sitting dead behind the old interception).

# [2026-08-12] Dev Log: pi as the 7th agent #552
- Why: pi (earendil-works/pi, ex badlogic/pi-mono) is the cleanest container-fit yet — no permission system at all, its own security doc says "run it in a contained environment". Multi-provider harness rounds out the herd.
- What: agents/pi.sh (oauth mounts ~/.pi rw — tokens auto-refresh; api-key passes provider env keys, mounts nothing, blank-overlays .pi/agent/auth.json which outranks env), deva.sh registration (auth tag, version label, mounts, autolink, status, env scrub of the 5 provider keys), image pin PI_CODING_AGENT_VERSION=0.84.1 (@earendil-works/pi-coding-agent, needs node >= 22.19 — NODE_MAJOR=22 covers it) through versions.env/Makefile/scripts/CI, scripts/test-pi-auth.sh (16 asserts). Trap dodged: @mariozechner scope is dead (moved to @earendil-works), and @mariozechner/pi is an unrelated vLLM tool.
- Result: 7 agents. test-pi-auth 16/16, release-utils 67/67, tooling test green. --trace deferred (no cctrace pi profile).

# [2026-08-09] Dev Log: context injection moves to local files #548
- Why: every launch appended the container block to tracked AGENTS.md/.claude/CLAUDE.md — phantom diffs, committed container-context lying to host agents, circular @imports triple-loading the block with contradictory persist lines.
- What: inject_workspace_context now writes CLAUDE.local.md (Claude Code's sanctioned local memory, per official docs) + a deva-owned AGENTS.md only when the workspace has none (survey of codex/grok/kimi/opencode sources: all read plain AGENTS.md; AGENTS.override.md SHADOWS team files so it's unsafe to auto-write; kimi's .kimi-code/AGENTS.md is the only additive slot). Both excluded via .git/info/exclude (worktree-safe via rev-parse --git-path); legacy blocks healed on next launch, marker-only files removed. Repo's own polluted AGENTS.md rewritten (imports + block removed), untracked .claude/CLAUDE.md residue deleted.
- Result: `git status` stays clean in every workspace. Open: gemini gets no context file (never did — reads only GEMINI.md).

# [2026-08-09] Dev Log: --trace port pin, HOST_NET awareness, portless URL #547
- Why: `--trace` was broken two ways — cctrace >= 0.36 binds 8722 while deva publishes 9317 (browser poll never connects), and HOST_NET=true makes `docker port` permanently empty (false "created without the trace port" warning on every reattach).
- What: `cctrace --port 9317` pinned in all four traced agents; setup_trace_ui_port/announce_trace_ui detect host networking (skip -p, loopback URL, NetworkMode check on reattach); host PORT env honored (portless-style); portless `cctrace` alias registered per traced launch so the UI/dashboard live at a stable https://cctrace.localhost route (DEVA_TRACE_PORTLESS=0 opts out, DEVA_TRACE_URL overrides); DEVA_TRACE_UI_URL exported into the container on create AND reattach for the statusline trace chip.
- Result: `deva claude --trace` opens the UI again under both port-publish and HOST_NET; dashboard has one bookmarkable URL. Statusline chip contract: prefer DEVA_TRACE_UI_URL, fallback http://localhost:$CCTRACE_SERVER_PORT (patch proposed against statusline PR #9). Open: multi-session cctrace in one published container walks to 9318+ unpublished.

# [2026-08-07] Dev Log: KIMI_WEBBRIDGE_VERSION joins pin management #544
- Why: #543 (WebBridge browser tools for all agents) needs a pinned daemon+extension version, and pins added outside the flow rot — the round-trip guard exists because the heredoc is a second copy of the layout. Land the pin machinery first so #543 only adds consumers.
- What: WebBridge has no npm package; the CDN's version-first layout publishes latest/version.json ({"version":"vX.Y.Z", binaries with per-arch sha256}) — shared _webbridge_cdn_latest in release-utils.sh parses that. versions.env + VERSION_PIN_VARS + heredoc get KIMI_WEBBRIDGE_VERSION (v1.11.5). version-upgrade.sh resolves it outside the tool registry exactly like the cloakbrowser wrapper: CLI override → CDN → pin fallback, staleness gates the nothing-to-upgrade exit, --only kimi-webbridge, manifest display, pin-what-was-resolved. update-version-pins.sh gets a webbridge fetch type; versions-pr.sh a label; Makefile forwards the override. Tests: version.json fixture in both working curl fakes (tripwire hard-errors unknown URLs), pin-write assertion v1.12.0; outage + round-trip unchanged.
- Result: `make versions-up` maintains the WebBridge pin. Deliberately no --build-arg anywhere — nothing consumes the pin until #543; a WebBridge-only bump does trigger a full rebuild in that window (accepted, short-lived).

# [2026-08-06] Dev Log: opencode as the 6th agent #541
- Why: opencode's multi-provider client + zen/go subscription is worth having in the fleet, but it's the first XDG-native agent — state spans ~/.config/opencode, ~/.local/share/opencode (auth.json, sqlite session db), ~/.local/state/opencode instead of one dot-dir, which the canonical-entry machinery assumed.
- What: agents/opencode.sh (oauth mounts the XDG trio; api-key passes OPENCODE_API_KEY, mounts nothing, blank-overlays auth.json — it outranks the env key). agent_canonical_basenames grows nested entries; mount path needed no change (docker handles nested targets), but status display, autolink, config-home scaffold/warning, and the $HOME fallback each got opencode arms. Sandbox posture: opencode is allow-by-default in-workspace, so OPENCODE_PERMISSION only unlocks external_directory/doom_loop/.env-read asks; OPENCODE_DISABLE_AUTOUPDATE=1 since the image pins opencode-ai (OPENCODE_VERSION through versions.env, the round-trip heredoc, Makefile, Dockerfiles, CI/release/nightly, version-upgrade + registry). Cache dir deliberately not mounted (models.json + self-updater bin). --trace rejected with a pointer to thevibeworks/cctrace#89 (multi-provider wire needs per-host dialects; proposal filed). Tests: scripts/test-opencode-auth.sh (21 asserts, hermetic scratch-HOME dry-run), fixtures updated in test-install-agent-tooling, test_release_utils, tests/version-upgrade.
- Result: `deva.sh opencode` with subscription or service-account key; host prep = the three XDG dirs (cache excluded). Open: cctrace profile (cctrace#89), in-container device-code login flow untested against a real build until the next image bake.

# [2026-08-05] Dev Log: versions-up pins what it built and PRs the bump #538
- Why: team flow was `versions-up && versions-pin && build-cloak` plus a hand-written PR. versions-pin re-fetches upstream AFTER the build, so pins could drift to a version never build-tested (claude-code ships several times a day). Cloak wasn't covered by versions-up at all.
- What: version-upgrade.sh now builds cloak too (cloakbrowser wrapper resolved from npm, joins the manifest and --only), then writes versions.env from the exact resolved build args — write_version_pins moved to shared version-pins.sh, round-trip guard intact — and calls new scripts/versions-pr.sh: commit in a temp worktree detached at origin/main (push HEAD:chore/version-pins-refresh, user checkout untouched), gh pr create unless one is already open. PR=0 opts out; a failed PR stage warns and exits 0 — a dead push must not sink a finished build. Tests: cloak build args, pin write, outage no-write, PR soft-fail in tests/version-upgrade.sh; hermetic real-git-fake-gh suite in tests/versions-pr.sh.
- Result: one command replaces the 3-command dance and pins are guaranteed build-tested. versions-pin stays for pin-only refresh; build-cloak stays standalone.

# [2026-07-28] Dev Log: home dir chown race bricks containers #506
- Why: intermittent `env: 'claude': Permission denied` on fresh containers. /home/deva stuck at build UID 1001 mode 750 (noble HOME_MODE) after remap to host UID — user can't traverse its own home. usermod's implicit home-tree chown walks live host mounts (~/.claude churning under concurrent sessions), aborts mid-walk with rc=12 AFTER updating passwd; shadow chowns the top dir last, so it never gets fixed. The 7511464 whitelist chowns subdirs, never $DEVA_HOME itself. Latent since 5807889 dropped the recursive home chown; only bites when the walk races live mounts, which is why sibling containers were fine.
- What: explicit non-recursive `chown "$DEVA_UID:$DEVA_GID" "$DEVA_HOME"` in setup_nonroot_user, after the usermod block, using the adapted DEVA_UID so the usermod-failed-entirely variant stays consistent. Devlog with full forensics in docs/devlog/20260728-home-dir-chown-race.org. Verified by fault injection: stub usermod (passwd updated, chown skipped, exit 12) reproduces the brick unpatched, comes out clean patched.
- Result: half-succeeded UID remaps no longer brick containers. Bricked-container first aid: `docker exec <c> chown <uid>:<gid> /home/deva`. Open: entrypoint has zero test coverage — two "Permission denied" regressions shipped from the same function; the usermod stub is a ready-made regression test.

# [2026-07-27] Dev Log: DEVA_AUTH_TAG for in-container account identity #496
- Why: two claude containers on `--auth-with a.credentials.json` / `b.credentials.json` are indistinguishable from inside — /status shows the shared `.claude.json`'s oauthAccount (whoever logged in last), and claude-code-statusline's "account-scoped" caches under the shared `~/.claude/statusline` actively bleed across accounts (B renders A's 5h/7d bars whenever A fetched last; profile.cache sticks to the first account for 24h). Credentials files carry no identity — tokens rotate, no email/uuid — so the runner is the only party that knows which account a container talks as.
- What: hoist generate_auth_tag() out of the container-name rewrite branch (it already produced `auth-default | auth-file-<stem> | api-key-<last4> | env` for naming and the `deva.auth_tag` label) and export it as `DEVA_AUTH_TAG` on every run. No naming/label change. Verified all three modes via scratch-HOME `--dry-run`.
- Result: in-container tooling gets a stable account handle. Statusline side (chip + per-account cache dirs keyed on the tag) lands in claude-code-statusline. /status stays wrong by design until a per-account `.claude.json` overlay exists — follow-up candidate for `--auth-with`.

# [2026-07-27] Dev Log: cloak release policy + closing the unverified VNC/daemon gap #456
- Why: two loose ends before shipping. (1) The 2026-07-21 entry left "x11vnc serving RFB and a live daemon inside the built image" unverified — that env couldn't apt-install. (2) release.yml made the GitHub Release `needs` the cloak build, so a ~200MB Chromium bake per arch (arm64 under QEMU) sat on the critical path of every release, including patch releases that touch nothing in that layer.
- What:
  - Live verification against the built `:cloak` image (wrapper 0.5.2, Chrome 146.0.7680.177): x11vnc answers the RFB handshake on :5900 with `RFB 003.008`; cloak-browserd serves CDP on 127.0.0.1:9222; a separate playwright-core client `connectOverCDP`s, drives a page, and the daemon survives that client's `close()`. Stealth confirmed live: UA spoofs `Windows NT 10.0`, `navigator.webdriver === false`. First probe raced the daemons — both are up ~4s after boot, so poll the ports, don't poll only the display.
  - Agent-facing footgun found while proving it: `page.setContent()` on a fresh daemon page hangs waiting for a `load` event that never fires. `goto('data:text/html,...', {waitUntil:'domcontentloaded'})` is the working equivalent — documented in the skill.
  - Release policy: cloak is an auxiliary image on its own cadence, NOT a general releasable profile. It holds no agent CLIs, and its content only moves when Dockerfile.cloak / cloak-entrypoint.sh / CLOAKBROWSER_WRAPPER_VERSION move — never on a deva.sh version bump. So the cloak job is now `continue-on-error: true` and is OUT of the `release` job's `needs`; release notes present `:cloak` as the rolling tag and mark `:vX.Y.Z-cloak` as possibly lagging. Nightly already skipped cloak for the same reason.
- Result: all four live proofs pass; `make test-cloak` green. The structural point: an optional 200MB capability layer must never be able to fail the mandatory release artifact. Follow-up filed for the profile registry — profile identity is currently duplicated across deva.sh, Makefile, and three workflows.

# [2026-07-21] Dev Log: cloak always-on browser + VNC + persistent profile #456
- Why: three asks for auth sites in the cloak browser — (1) VNC auto-secured with a password, (2) an always-on browser the agent can drive freely, (3) mount what preserves the whole session to the host. Verified the load-bearing assumption first in a throwaway cloak container: a persistent CloakBrowser launched with `--remote-debugging-port` exposes a CDP endpoint a SEPARATE Playwright client reaches via connectOverCDP, drives, and the browser survives that client disconnecting. So one daemon can back both the human (VNC) and the agent (CDP).
- What:
  - scripts/cloak-browserd.mjs: daemon holding launchPersistentContext (headed :99, userDataDir, `--remote-debugging-port=9222 --remote-debugging-address=127.0.0.1`), relaunch-on-close, SIGTERM-clean. Absolute import of cloakbrowser (lives outside $CLOAK_APP_DIR). Verified end-to-end (daemon up → agent connectOverCDP drives it → persists after disconnect).
  - docker-entrypoint.sh maybe_start_cloak_browser: starts the daemon AFTER setup_nonroot_user (post UID/GID remap) so the mounted profile is written as the host UID — starting it in cloak-entrypoint (pre-remap) would leave 1001-owned files the agent can't touch. Idempotent under flock + a CDP-port probe: boot (`tail -f /dev/null`) starts it once under PID 1's tree, later agent execs find it up and skip. Verified branch logic with mocks (gate off, port-up skip, start path).
  - deva.sh: `--cloak-browser`/`DEVA_CLOAK_BROWSER` (env + CDP endpoint + auto-mount `~/.config/deva/cloak-profile`→`/home/deva/.cloak-profile`, first-writer-wins). `--cloak-vnc` implies it (blank display otherwise). setup_cloak_runtime = one image guard + one warning + correct order. VNC auto-password: generated when unset, printed once in the announce; the var name contains PASSWORD so deva's existing redaction masks it in --debug. announce_cloak_browser prints the CDP endpoint + host profile path.
  - Bug caught in test: the VNC password gen `tr -dc ... </dev/urandom | head -c8` took SIGPIPE under `set -o pipefail` (head closes the pipe) → killed the whole launch. Fixed to read a finite `head -c 128 /dev/urandom` chunk then filter+cut. This is the [[feedback_bash_set_u_arrays]] family of set-flag footguns.
  - Makefile test-cloak: assert x11vnc + `node --check` the daemon. Skill rewritten: always-on browser (agent uses connectOverCDP, NOT its own launch()), VNC login flow, exactly which dir to mount (userDataDir = whole session) and which NOT (/opt/cloakbrowser = baked binary).
- Result: full dry-run matrix green (vnc implies browser+profile+port+auto-pass; browser-only no port; off-profile warns; explicit password respected). NOT verified here: x11vnc serving RFB and a live daemon inside the built image — this env's network 502s the apt mirrors so I can't rebuild/apt-install. `make build-cloak && make test-cloak` on the host confirms; the CDP daemon itself is proven against the existing image.

# [2026-07-21] Dev Log: cloak VNC for authenticated sites #456 (initial VNC cut; extended by the always-on-browser entry above)
- Why: cloak agents need to reach sites behind a login. You can't mount the host's Chrome cookies — macOS encrypts cookie values with a Keychain key the Linux container can't reach, so the DB is undecryptable inside deva. And the interactive part of a login (MFA, captcha) needs a human at a real display, which headed-on-Xvfb doesn't offer. Verified the two load paths in the live container first: `launchContext({contextOptions:{storageState}})` loads (top-level `storageState` is silently dropped — a footgun, documented), and `launchPersistentContext({userDataDir})` persists cookies-with-expiry across reopens (session cookies are memory-only).
- What: opt-in VNC into the cloak Xvfb display so a human logs in once, then a mounted profile carries the session to later headless runs.
  - Dockerfile.cloak: +x11vnc in the apt layer.
  - cloak-entrypoint.sh: when DEVA_CLOAK_VNC=1, start `x11vnc -display :99 -rfbport 5900 -forever -shared -bg`. Binds 0.0.0.0 in-container ON PURPOSE — the boundary is deva publishing to host loopback only; -localhost would make docker's port-proxy unreachable. DEVA_CLOAK_VNC_PASSWORD → -rfbauth, else -nopw with a loud warning.
  - deva.sh: `--cloak-vnc` flag (+ DEVA_CLOAK_VNC env), setup_cloak_vnc probes a free host port from 5900 and publishes `-p 127.0.0.1:PORT:5900` + passes the env in; guarded to the cloak image; announce_cloak_vnc prints the URL and warns when attaching to a warm container that was created without the port (reachability is fixed at create, same constraint as the trace UI).
- Result: dry-run matrix verified (port+env only with -p cloak + vnc; off-profile warns; free-port probe skips a busy 5900→5901). Entrypoint VNC block branch/args verified via a mocked x11vnc (-nopw vs -storepasswd/-rfbauth). NOT verified here: x11vnc actually serving RFB — this env's network 502s the apt mirrors so x11vnc can't be installed/rebuilt in-container; confirm on the host rebuild (`make build-cloak`).

# [2026-07-21] Dev Log: traced launches dead + -p cloak no-op — two field breakages
- Why: after rebuilding images, every `--trace` launch died with "failed to launch ephemeral container" and no error; and `-p cloak` (and even env `DEVA_DOCKER_TAG=cloak`) kept launching the rust image when `~/.config/deva/.deva` pinned `DEVA_DOCKER_TAG=rust`.
- What:
  - Trace: the #414 flock rework ended the CA-install subshell on `[ "$VERBOSE" = "true" ] && echo ...`; with VERBOSE unset the failed test became the subshell's exit status, and under `set -e` the entrypoint died right after the agent banner — silently, only in freshly built images (the entrypoint is baked). Fix: explicit `exit 0` before the subshell closes. Verified A/B: baked image dies, overlay-fixed image runs `deva.sh claude --trace --rm -Q -- --version` end-to-end (cctrace MITM up, trace file written). Rebuild images to pick this up.
  - Precedence: `apply_config_value` unconditionally clobbered `DEVA_DOCKER_IMAGE/TAG` and set `*_ENV_SET=true`, so config files beat the real environment and `resolve_profile` treated `-p` as already-satisfied. Now `*_SOURCE` (env|config) is tracked: config never overrides env, and an explicit CLI `-p` (new `PROFILE_FROM_CLI`) overrides a config-sourced tag. Contract: environment > config files > `-p` > default. scripts/test-image-precedence.sh pins all four cases and runs in CI; it `env -u`s the deva container's own `DEVA_DOCKER_TAG` so the harness env can't fake results — which is exactly how the bug hid in earlier dry-run smokes.
- Result: both repro commands (`deva -p cloak`, `DEVA_DOCKER_TAG=cloak deva -p cloak claude` with a rust-pinned config) now resolve `:cloak`; traced launch verified live against the host daemon.

# [2026-07-20] Dev Log: cloak profile — CloakBrowser stealth Chromium image #456
- Why: agents in the sandbox need a browser that passes bot detection (Cloudflare, FingerprintJS, reCAPTCHA scoring); plain Playwright headless in the rust image fails those checks. CloakBrowser is a source-patched Chromium with the same Playwright API — run it headed on a virtual display inside the container.
- What:
  - Dockerfile.cloak extends :rust: apt layer (xvfb/openbox/xdotool + anti-bot font packages), wrapper+playwright-core installed into CLOAK_APP_DIR=/opt/cloak (not global — bare ESM specifiers don't resolve from a global install), `cloakbrowser install` bakes the Chromium binary at build time with auto-update off (hermetic; the free v146 binary stays on GitHub Releases forever). Kept tini as PID 1 and restated `CMD ["claude"]` — redeclaring ENTRYPOINT resets the inherited CMD.
  - cloak-entrypoint.sh: clean stale X locks, Xvfb :99 (1920x1080x24), poll display-ready via xdotool (bounded ~10s), openbox for --start-maximized, then exec docker-entrypoint.sh.
  - deva.sh: `-p cloak` profile, ghcr tag `cloak`, local-tag fallback cloak > rust > latest; skills/deva-cloak documents agent-side usage (DEVA_CLOAK=1 marker, run from $CLOAK_APP_DIR).
  - Version pin CLOAKBROWSER_WRAPPER_VERSION (wrapper hardcodes per-arch Chromium versions, so it pins Chromium too) wired through versions.env, Makefile (+VERSION_QUERY_OVERRIDES), version-pins.sh VERSION_PIN_VARS, update-version-pins.sh heredoc+refresh — the first draft omitted the heredoc entry, so `make versions-pin` would have silently deleted the pin.
  - CI: paths-filtered cloak-image.yml builds on ghcr :rust and runs make test-cloak; release pushes :cloak and :vX.Y.Z-cloak (BASE_IMAGE = the release's -rust tag). Nightly skips cloak: that layer has no agent CLIs, and the ~200MB Chromium bake would double nightly cost for nothing.
- Result: cloak rides feat/kimi-agent (#455) — bundling two features on one branch violates our one-branch-per-issue rule; noted for the PR split. Build verified via docker on the host socket; test-cloak asserts cloakbrowser info + display geometry.

# [2026-07-20] Dev Log: add kimi agent (Moonshot Kimi Code CLI) #455
- Why: Moonshot shipped an official coding-agent CLI (@moonshot-ai/kimi-code, bin `kimi`); deva should launch it like claude/codex/gemini/grok. Traced the grok integration (commit 93a59e0) via ccx as the template.
- What:
  - agents/kimi.sh: oauth default (mount ~/.kimi-code; device-code `kimi login`, no browser needed) + api-key; appends `--yolo` (auto-approve tool calls, still allows clarifying questions — not `--auto`) since the container is the sandbox.
  - The auth divergence that broke the premise: kimi reads NO API key from the shell (docs: `export KIMI_API_KEY` does nothing; creds only from ~/.kimi-code/config.toml). The one shell channel is the `KIMI_MODEL_*` family, which synthesizes an in-memory provider. So api-key mode maps `KIMI_CODE_API_KEY` -> `KIMI_MODEL_{NAME=k3,API_KEY,PROVIDER_TYPE=kimi,BASE_URL=https://api.kimi.com/coding/v1}` (override via DEVA_KIMI_MODEL/DEVA_KIMI_BASE_URL). Verified end-to-end with a real sk-kim… key: the key auths only against api.kimi.com/coding/v1 (moonshot.ai rejects it), models k3/kimi-for-coding/highspeed, and the key is never persisted to config.toml -> no ~/.kimi-code mount in api-key mode, nothing on disk.
  - deva.sh: canonical entry .kimi-code, autolink ~/.kimi-code, KIMI_* env filtering, config-home mkdir/warn/dispatch. Simpler than grok — no default_credential_target_path (env-only key), so no auth.json overlay; kimi's npm bin is a plain symlink to dist/main.mjs (no self-update trampoline, native/ only darwin+win32), so no pin_platform_binary and no update-guard tmpfs.
  - KIMI_CODE_VERSION=0.28.0 pinned through versions.env, Makefile, Dockerfile(+rust), version-pins/upgrade/update scripts, release-utils TOOL_REGISTRY, ci/nightly/release workflows, install.sh + install-agent-tooling.sh. Tests: release-utils registry counts, version-upgrade mock (curl fixtures + outage label), install-tooling stub, and new scripts/test-kimi-auth.sh (12 assertions on the KIMI_MODEL_* wiring, redaction, naming, no-mount, overrides, missing-key error).
- Result: deva.sh kimi works in both auth modes (DEVA_NO_DOCKER dry-run + local `kimi -p` through KIMI_MODEL_* verified); full test suite green. Docker image build not verifiable in this container (no daemon); the fan-out is validated by the version tooling + assertions. NOTE: docs/authentication.md documents the unique no-shell-env auth model so users don't hit the same KIMI_CODE_API_KEY confusion.

# [2026-07-10] Dev Log: deva-tmux — tmux as a built-in module, both transports #412
- Why: tmux interaction was four loose scripts with zero deva.sh integration; #406 built the right transport (ssh) but deleted the socat fallback and stayed a loose script. Direction split matters: host->container (deva.sh shell) and agent<->agent (tmux-bridge) keep the sandbox; container->host breaks it and must be opt-in.
- What:
  - scripts/deva-tmux (new, baked into both images): ls/attach/tmux/bridge/setup/doctor with transport backends — ssh default (authenticated, launchd-durable, host-side tmux client so zero protocol coupling), socat fallback (unauthenticated TCP, warns loudly). DEVA_TMUX_TRANSPORT=auto|ssh|socat; auto probes ssh then socat. Both transports land on /tmp/host-tmux.sock -> tmux-bridge Layer 2 unchanged
  - inert-without-provisioning is the security property: baked binary + no key + no daemon = no host reach. deva.sh --host-tmux is the opt-in: mounts ~/.ssh ro (dedup-safe, user -v wins), passes DEVA_HOST_USER, launcher's deva-tmux copy overrides the image copy in repo mode (skew insurance)
  - deva.sh tmux command group (host side): setup writes your OWN authorized_keys — the #406 draft did this from inside the container via a docker host-mount, which is exactly the host-reach pattern the tool exists to gate; moving it host-side dissolved the scariest code. host-daemon start|stop|status wraps the socat daemon (inline fallback when scripts/ absent). doctor for the host view
  - deva-bridge-tmux -> compat shim (old flags -> env -> deva-tmux bridge start --transport socat --foreground); deva-bridge-tmux-host unchanged; tmux-bridge stays vendored byte-for-byte (read-guard TTL idea goes upstream, not a fork)
  - found+fixed in live test: backgrounded ssh -N -L inherited the caller's stdout, so `deva-tmux bridge start | tail` hung forever waiting for EOF — the #406 draft had the same latent bug. Bridge children now detach stdio to a state-dir log
- Result: verified live against a real macOS host from inside the dev container — doctor sees both transports, ssh bridge + socat bridge both land the host server on the socket, native tmux client and tmux-bridge list work through it, lifecycle idempotent, socket cleaned on stop; mount-shape suite asserts off/on/dedup provisioning shapes; shellcheck severity=error clean

# [2026-07-10] Dev Log: repo surface burnish #409
- Why: product ships four agents but half the storefront said three; agents visiting the repo had no llms.txt; nightly 2026-07-09 failed on a transient ubuntu mirror sync and partially published (base pushed, rust did not — nightly/nightly-rust tags diverged a day)
- What:
  - drift kill: docs/index.md tagline + agent list, mkdocs site_description, deva.sh --help header now say four agents
  - llms.txt at repo root per the agent-surface pattern: blockquote identity, distribution forms, install, curated docs entry points; README grew a one-line agent pointer
  - Dockerfile + Dockerfile.rust: apt Acquire::Retries=3 (the exact 07-09 failure mode); nightly-images.yml grew a verify job that docker-manifest-inspects all four published tags — assert the artifact, not the exit code
  - repo settings (not in this PR): description/topics/homepage updated for grok + discovery keywords
- Result: no three-agent phrasing left outside history; an agent can recommend + install deva from one fetch of llms.txt; nightly flakes retry and a push that produces no pullable manifest goes red
- Deferred: 9 stale remote branches all carry unique commits — need human triage; v0.14.0 release is ripe (grok + proxy work sitting in Unreleased)

# [2026-07-09] Dev Log: add grok agent (official xAI Grok CLI) #403
- Why: xAI shipped an official coding-agent CLI (x.ai/cli, npm @xai-official/grok); deva should launch it like claude/codex/gemini. Not to be confused with community superagent-ai/grok-cli (npm grok-dev) — different product, same bin name.
- What:
  - agents/grok.sh: oauth default (mount ~/.grok) + api-key (XAI_API_KEY); appends --always-approve (grok's bypassPermissions alias) since the container is the sandbox
  - deva.sh: canonical entry .grok, autolink ~/.grok, XAI_API_KEY env handling. api-key mode mounts NO ~/.grok (grok credential priority: model.api_key > model.env_key > session token > XAI_API_KEY — anything a mounted config carries can outrank the exported key; per #403 spec and Codex review). Blank auth.json overlay kept as defense for explicit -v mounts
  - install-agent-tooling.sh pin_grok_platform_binary: grok's npm bin is a trampoline that resolves ~/.grok/bin/grok FIRST, and postinstall parks the ~125MB real binary there (self-update dir); a host mount would shadow it (macOS binary -> exec format error). Move the binary to ~/.local/bin, repoint the npm bin, rm ~/.grok/bin
  - deva.sh append_grok_update_guard: the reverse hole, found in review and reproduced against the real 0.2.93 — a mounted config.toml without the postinstall's `[cli] installer = "npm"` marker flips the updater to installer=internal, and `grok update` re-creates ~/.grok/bin + ~/.grok/downloads ON THE HOST MOUNT (Linux binary shadows a macOS host CLI via the host trampoline). Fix: tmpfs over both dirs whenever a host dir lands at /home/deva/.grok; updater writes die with the container
  - docker-entrypoint.sh: grok version header, verbose diagnostics, ensure_agent_binaries
  - GROK_CLI_VERSION pin wired through versions.env, Makefile, Dockerfile(+rust), version-pins/upgrade/report/resolve scripts, ci/nightly/release workflows; tests extended (release-utils registry, version-upgrade mock, install-tooling, version-targets, mount-shape grok + update-guard + api-key no-mount assertions)
- Result: deva.sh grok works with both auth modes (dry-run + mount-shape verified); grok pinned at 0.2.93; make versions-up picks up new upstream releases; host ~/.grok cannot be poisoned by in-container updates (tmpfs guard verified live: uid/gid/mode/size + noexec)

# [2026-07-07] Dev Log: switch --trace default from claude-trace to cctrace
- Why: claude-trace's node --require fetch hook only sees /v1/messages and dies on native Claude binaries; cctrace (thevibeworks/cctrace) MITM-captures everything (OAuth, usage/credits, MCP) and auto-detects npm vs native installs
- What:
  - `--trace` now runs `cctrace --no-open -- <claude args>` in agents/claude.sh, claude.sh (local + docker), and docker-entrypoint.sh (dsp injected after the first `--` instead of after `--run-with`)
  - install-agent-tooling.sh compiles cctrace from the npm tarball with `bun build --compile` into `~/.local/bin/cctrace`; compiled binary is required because bun's CLI eats the leading `--` separator
  - bun now installed system-wide via `BUN_INSTALL=/usr/local` (was a symlink into /root/.bun, unusable by the deva user)
  - pin renamed CLAUDE_TRACE_VERSION -> CCTRACE_VERSION=0.4.0 across versions.env, Makefile, Dockerfiles, CI workflows, release-utils registry, and tests
- Result: `deva.sh claude -- --trace` captures the full request surface; snapshots persist to `.cctrace/` in the workspace mount; claude-trace fully removed from images

# [2026-04-28] Dev Log: agent-context consolidation — ~/.claude as single source of truth [WIP]
- Why: agent customizations are scattered across three directories (=~/.claude/=, =~/.codex/=, =~/.agents/=), 10 concepts are duplicated between Claude Code agents and Codex skills and are already diverging, and the shared global instructions (GENERAL-AGENTS.md) copied into both =~/.claude/CLAUDE.md= and =~/.codex/AGENTS.md= are 30 lines out of sync
- What:
  - **[PLANNING]** Phase 1 — establish source of truth: =~/.claude/= is canonical; Claude Code agents/ are authoritative for the 10 duplicated concepts; =~/.claude/CLAUDE.md= is the master global instructions file
  - **[PLANNING]** Phase 2 — Codex sync mechanism: decision needed between symlinking =~/.codex/AGENTS.md= -> =~/.claude/CLAUDE.md= vs. a sync script that copies with Codex-specific adaptations; leaning toward symlink for zero-drift maintenance
  - **[PLANNING]** Phase 3 — deduplicate Codex skills: remove from =~/.codex/skills/= all 10 Claude Code agent duplicates (linus-committer, linus-rants, comment-flusher, etc.) plus 8 skills already covered by the superpowers plugin in CC (brainstorming, executing-plans, writing-plans, dispatching-parallel-agents, subagent-driven-development, skill-creator-6rok, using-superpowers, codex-primary-runtime); retain Codex-only skills: docker-compose-safe-deploy, systematic-debugging, test-driven-development, verification-before-completion, finishing-a-development-branch, using-git-worktrees, receiving-code-review, writing-skills
  - **[PLANNING]** Phase 4 — clean =~/.agents/=: this directory is dead weight; Claude Code does not scan it; Codex only scans .agents/ walking up from cwd, not from HOME; decide whether to archive the telegram TS package and repurpose the dir as a shared skill source, or delete it entirely
  - **[PLANNING]** Phase 5 — purge stale files: delete all .bak/.backup files from =~/.claude/= and =~/.codex/= (~1MB), delete empty =~/.codex/instructions.md=, clean =~/.claude/.claude.json= backup chain
  - **[PLANNING]** Phase 6 — document the layout: brief README or section in CLAUDE.md covering what lives where, how to add new skills/agents, and the Codex sync workflow

- Open decisions:
  1. Symlink =AGENTS.md= -> =CLAUDE.md=, or keep separate with a sync script? (symlink eliminates drift but loses ability to add Codex-specific front matter)
  2. Kill the 10 Codex duplicates entirely, or keep for standalone Codex use without deva? (Claude Code + superpowers already covers the gap when running inside deva)
  3. =~/.agents/=: repurpose as shared skill source readable by both tools, or delete?
  4. Should unique Codex workflow skills (TDD, systematic-debugging, finishing-a-development-branch, etc.) be ported back into Claude Code agents?

- Result: **[WIP — no files changed yet]** planning entry only; execution blocked on the four decisions above

# [2026-04-13] Dev Log: adopt smux tmux-bridge as layer-2 agent comms
- Why: deva-v2 proposal left the agent-to-agent transport CLI as an open question; smux (github.com/ShawnPana/smux) shipped exactly the shape we sketched (read/type/keys/label/envelope) in 403 lines of bash, MIT-licensed. Reinventing it would be waste. The existing `deva-bridge-tmux` (socat TCP) is layer 1 (kernel boundary); `tmux-bridge` is layer 2 (semantic). They compose cleanly.
- What:
  - vendored `scripts/tmux-bridge` byte-for-byte from upstream commit `95bf0b6` (SHA256 `ed66862b...`), not downloaded at build time, so image builds stay reproducible and auditable
  - recorded provenance in `scripts/tmux-bridge.VENDORED` and shipped the upstream MIT license at `scripts/THIRD_PARTY_LICENSES/smux-LICENSE`
  - installed `tmux-bridge` into container images at `/usr/local/bin/tmux-bridge` alongside existing `deva-bridge-tmux` (Dockerfile COPY + chmod)
  - wrote `docs/tmux-bridge-agent-comms.md` covering the two-layer composition, security model, socket detection order, and the read-before-act guard (sentinel at `/tmp/tmux-bridge-read-<pane_id>`, cleared on any write — main safety net against an agent hallucinating into the wrong pane)
  - added CI smoke step that builds an ephemeral tmux server inside the image and exercises the full CLI surface: `list`, `name`, `resolve`, `read`, `type`, plus a negative assertion that the read-guard blocks a second `type` without an intervening `read`
  - did not touch `deva.sh`, auth wiring, or `docker-entrypoint.sh` — layer 2 is purely additive
- Result: agents inside deva containers can now drive each other's tmux panes with a single 403-line CLI that was not ours to write. Layer 1 (our own socat tunnel) and layer 2 (vendored smux) compose: once `deva-bridge-tmux` is running, setting `TMUX_BRIDGE_SOCKET=/tmp/host-tmux.sock` (or just attaching to tmux via `-S`) lets `tmux-bridge` target panes on the HOST tmux server from inside the container. Layer 3 (coordinator/router with text envelopes, state detection, scratchpad) remains an open design question tracked in `docs/devlog/260401-deva-v2-proposal.org`; this PR intentionally does not touch it.

# [2026-03-11] Dev Log: deva.sh docs spine for OSS release
- Why: the repo had a decent landing page but still dumped too much context into one README and did not read like an organized OSS project
- What:
  - rewrote `README.md` as the deva.sh front page instead of a giant mixed-purpose document
  - added `docs/index.md`, `docs/quick-start.md`, `docs/how-it-works.md`, `docs/philosophy.md`, `docs/authentication.md`, `docs/advanced-usage.md`, and `docs/troubleshooting.md`
  - revalidated the docs against real `--dry-run` output instead of just `--help`
  - corrected the docs and CLI help to describe persistent containers as project-scoped shapes, not a naive single-container story
  - fixed auth-specific persistent naming to include the agent and fixed Copilot `--dry-run` so it no longer starts the proxy
  - retargeted the docs site config to `docs.deva.sh`, added a GitHub Pages workflow path for the docs subdomain, and kept CI docs-build validation
  - added a nightly image workflow that resolves latest upstream tool versions and publishes `nightly` and dated nightly container tags without creating fake semver releases
  - factored version resolution into a shared script so nightly and tagged release images stop drifting, and removed the fake "commit during release workflow" step
  - aligned `CHANGELOG.md` and contribution guidance with the new docs split
- Result: the repo now has an actual docs spine for onboarding, internals, auth, and advanced workflows, the documented behavior matches the observed runtime shape, docs can live on `docs.deva.sh`, and both nightly and tagged image builds use one consistent version-resolution path instead of hand-wavy workflow divergence

# [2026-03-11] Dev Log: OSS repo polish and auth mount cleanup
- Why: the repo still looked half-finished in public, the installer lagged behind the actual agent set, and recent auth switching work exposed ugly mount behavior
- What:
  - added `LICENSE`, `SECURITY.md`, and `CONTRIBUTING.md`
  - rewrote `README.md` into a cleaner OSS landing page with badges, quick start, auth, config-home, and security sections
  - fixed `install.sh` to install `gemini.sh` and `shared_auth.sh`, and cleaned the installer output
  - fixed Claude `--auth-with api-key` to pass `ANTHROPIC_AUTH_TOKEN` and `ANTHROPIC_BASE_URL`
  - replaced credential backup/restore with auth-file overlay mounts, filtered junk from config-home fan-out, and stopped `--dry-run` from writing files
  - fixed `workflows/RELEASE.md` to use `deva.sh` as the version source
- Result: the repo now reads like an actual OSS project, fresh installs match the current feature set, and auth switching is less fragile ahead of the 0.9.2 release


# [2026-01-07] Dev Log: Fix version-upgrade build resilience
- Why: `make versions-up` exited 56 during GitHub API changelog fetch - GitHub API 403 rate limit (60/hour) from unauthenticated curl
- What:
  - Changed `fetch_github_releases()` and `fetch_recent_github_releases()` in `scripts/release-utils.sh` from `curl` to `gh api` for authenticated requests
  - All changelog fetch functions now fail gracefully with `{ echo "(fetch failed)"; return 0; }` instead of `|| return` (was causing `set -e` script abort)
  - Added fallback in `load_versions()` - network fetch failure uses current image version instead of empty string
  - Added pre-build version check in `scripts/version-upgrade.sh` - warns about missing versions but proceeds with build
- Result: Build script resilient to transient network failures and GitHub rate limits. Changelog display is best-effort, won't block builds.

**Files changed**:
- `scripts/release-utils.sh` (lines 175, 221, 452, 480)
- `scripts/version-upgrade.sh` (lines 82-95)

# [2025-11-27] Dev Log: Docker-in-Docker auto-mount support
- Why: Common dev workflow need - testing containers, building images, CI/CD simulation inside deva environments
- What: Auto-mount Docker socket (`/var/run/docker.sock`) by default with graceful detection, opt-out via `--no-docker` flag or `DEVA_NO_DOCKER=1`, quick permission fix (chmod 666) for deva user access
- Result: DinD works out-of-box on Linux/macOS/WSL2, no manual socket mounting needed, aligns with YOLO philosophy (make it work, container is the boundary)

# [2025-10-26] Dev Log: Custom credential files via --auth-with
- Why: Users have multiple credential files, needed direct path support beyond predefined auth methods
- What: `--auth-with /path/to/creds.json` now works, auto-backup existing credentials, workspace session tracking in `~/.config/deva/sessions/*.json`
- Result: Flexible credential switching, backward compatible with predefined methods (claude/api-key/bedrock/etc)

# [2025-09-30] Dev Log: Persistent container reuse with tmux-style UX (#108)
- Why: Per-invocation containers were slow, stateless, and clobbered each other; we wanted tmux-like persistence.
- What:
  - Container naming settles on `deva-<parent>-<project>` for the shared instance and `--rm` for throwaway runs, avoiding cross-repo collisions.
  - Subcommands (`ps`, `attach`, `shell`, `stop`, `rm`, `clean`) mirror docker/tmux; smart auto-select handles the single-container case; `attach` boots an agent, `shell` drops into zsh.
  - Global mode (`-g`) exposes containers outside the current tree while keeping local defaults sane; lifecycle keeps containers detached but exec-ready.
  - Cleanup: removed Linux-only flock, dead attach helpers, and stray comments to stay shellcheck-clean without breaking macOS.
- Result: Containers now persist per project with faster warm starts, intuitive control flow, and no platform regressions.

# [2025-09-23] Dev Log: Multi-auth design for deva framework
- Why: Port mature multi-auth system from claude.sh to support different AI providers (Anthropic, OpenAI, AWS, Google, GitHub) across all agents.
- What:
  - **Design Decision**: Agent-level auth (`deva.sh claude --auth-with bedrock`) over global-level (`deva.sh --auth-with bedrock claude`)
  - **Auth Method Naming**: `claude`=Claude.ai OAuth, `chatgpt`=ChatGPT OAuth, `copilot`=GitHub Copilot proxy (different API endpoints per agent)
  - **Copilot Complexity**: Claude uses Anthropic endpoints (`/v1/messages`, `ANTHROPIC_BASE_URL`), Codex uses OpenAI endpoints (`/v1/chat/completions`, `OPENAI_BASE_URL`)
  - **Auth Matrix**: Claude supports claude/oat/api-key/bedrock/vertex/copilot; Codex supports chatgpt/api-key/copilot; copilot works via different proxy endpoints
  - **Implementation Plan**: Each agent parses --auth-with, shared copilot proxy management, agent-specific env vars and endpoints
- Result: Agent-level auth with provider-specific implementations. Copilot proxy serves both Anthropic and OpenAI formats but agents configure different base URLs and env var namespaces.

## More about --auth-with copilot

### Claude Code with --auth-with copilot:
- Uses ANTHROPIC_BASE_URL=http://localhost:4141
- Uses ANTHROPIC_API_KEY=dummy
- Hits endpoint: POST /v1/messages (Anthropic format)
- Proxy translates: Anthropic messages → OpenAI format → GitHub Copilot

### Codex with --auth-with copilot:
- Uses OPENAI_BASE_URL=http://localhost:4141
- Uses OPENAI_API_KEY=dummy
- Hits endpoint: POST /v1/chat/completions (OpenAI format)
- Proxy handles: OpenAI format → GitHub Copilot (direct)

### Complete Auth Matrix

  | Agent  | claude | oat | api-key | bedrock | vertex | chatgpt | copilot                  |
  |--------|--------|-----|---------|---------|--------|---------|--------------------------|
  | Claude | ✅     | ✅  | ✅      | ✅      | ✅     | ❌      | ✅ (Anthropic endpoints) |
  | Codex  | ❌     | ❌  | ✅      | ❌      | ❌     | ✅      | ✅ (OpenAI endpoints)    |



# [2025-09-19] Dev Log: Profile-only UX; decouple build from run
- Why: Running agents should be trivial; mixing build concerns into the run wrapper created ambiguity (pull vs build, tag vs Dockerfile) and too many knobs. Teams need predictable per‑project defaults.
- What:
  - Added `--profile`/`-p` (canonical).
  - Rust maps to `ghcr.io/thevibeworks/deva:rust` (same repo, tag-based).
  - Wrapper flags allowed before or after the agent; help and examples clarified.
  - Reserve `-p` for deva; pass agent prompt flags after `--` (breaking but explicit).
  - Config: default XDG root `~/.config/deva` with per-agent homes; `-c DIR` treated as DEVA ROOT when it contains `claude/` or `codex/`.
  - Auto-link legacy creds into DEVA ROOT by default (`~/.claude*`, `~/.codex`); disable with `--no-autolink`, `AUTOLINK=false`, or `DEVA_NO_AUTOLINK=1`.
  - Builder flags were WIP; not shipped. Removed from code; use Makefile targets (`make build`, `make build-rust`) or explicit `docker build` instead.
  - When an image:tag is missing, error now prints one‑liners per profile (Makefile + docker commands).
  - Makefile: add `build-rust`, `buildx-multi-rust`; bump CLI versions (Claude `1.0.119`, Codex `0.39.0`).
- Result: Zero‑thought startup, clean per‑project defaults via `.deva` PROFILE, reproducible paths with fewer CLI options, clearer fixes when images are absent.

Context (whole view):
- The real problem
  - Build concerns leaked into run UX; unclear precedence; too many flags.
  - Lack of per‑project defaults led to ad‑hoc flags per run.
- What users actually need
  - “deva” just runs; per‑project default profile; single explicit prepare step; actionable errors; reproducibility with pinned tags and Makefile targets.
- Better UX proposal (next)
  - `prepare` subcommand (pull tag; optionally build via env), `.deva` PROFILE first, auto-detect profile (Cargo.toml ⇒ rust), `doctor` diagnostics.

# [2025-09-18] Dev Log: Complete rebrand to deva.sh multi-agent wrapper
- Why: Transform claude-code-yolo from Claude-specific wrapper into unified multi-agent wrapper per #98. Enable Codex integration without breaking existing YOLO ergonomics.
- What: **COMPREHENSIVE REFACTOR**
  - **Architecture**: Built pluggable agent system with `agents/claude.sh` and `agents/codex.sh` modules, unified dispatcher `deva.sh`
  - **Container Management**: Project-scoped containers (`deva-<agent>-<project>-<pid>`), `--ps`/`--inspect`/`shell` commands with fzf picker
  - **Config Evolution**: `--config-home`/`-c` mounts entire auth homes (`.claude`, `.codex`) to `/home/deva`, new `.deva*` config files with `.claude-yolo*` back-compat
  - **Agent Safety**: Auto-inject safety flags (`--dangerously-skip-permissions` for Claude, `--dangerously-bypass-approvals-and-sandbox` for Codex)
  - **OAuth Protection**: Strip conflicting `OPENAI_*` env vars when `.codex/auth.json` is mounted to preserve OAuth sessions
  - **Backward Compatibility**: `claude-yolo` → `deva.sh claude` shim, deprecation warnings for `claude.sh`/`claudeb.sh`
  - **Documentation**: Complete rewrite of README, CHANGELOG, install scripts to reflect deva.sh-first workflow
- Result: **MAJOR VERSION** - claude-code-yolo is now "deva.sh Multi-Agent Wrapper". All legacy functionality preserved via shims, new multi-agent capabilities unlocked, Codex OAuth stable.

# [2025-09-16] Dev Log: Copilot API proxy integration
- Why: Add first-class support for GitHub Copilot (`copilot-api`) as Anthropic-compatible backend for Claude Code (local + Docker), resilient behind proxies.
- What:
  - New `--auth-with copilot` mode: token validation (saved or `GH_TOKEN`/`GITHUB_TOKEN`), local proxy lifecycle management.
  - Base URL wiring: local `ANTHROPIC_BASE_URL=http://localhost:4141`; Docker `http://host.docker.internal:4141` (+ entrypoint rewrite safety).
  - Proxy bypass: set `NO_PROXY`/`no_grpc_proxy` to include `localhost,127.0.0.1,host.docker.internal` so 4141 calls skip HTTP/gRPC proxies.
  - Model defaults: auto-detect from `/v1/models`; prefer `gpt-5-mini` for fast, fallback to `gpt-4o-mini`; main fallback `claude-sonnet-4`.
  - Docker: auto-pick models from host proxy when unset; pass via `-e` to claude in container.
- Result: Copilot proxy works reliably in both modes; sane defaults without manual env; no more proxy misroutes.


# [2025-07-10] Dev Log: Complete namespace migration to thevibeworks
- Why: Migrate from lroolle org to thevibeworks, shorten Docker image name for cleaner registry
- What: Updated all references, Docker images, URLs across entire codebase, kept command name for backward compatibility
- Result: Clean migration with repo at thevibeworks/claude-code-yolo, Docker image at thevibeworks/ccyolo, command stays claude-yolo

**Changes Made**:
- Repo: `lroolle/claude-code-yolo` → `thevibeworks/claude-code-yolo`
- Docker: `ghcr.io/lroolle/claude-code-yolo` → `ghcr.io/thevibeworks/ccyolo`
- Command: Kept `claude-yolo` (backward compatibility)
- Project: Kept "Claude Code YOLO" title

**Files Updated**: Makefile, README.md, CLAUDE.md, claude.sh, claude-yolo, install.sh, Dockerfile, CHANGELOG.md, DEV-LOGS.md, scripts/, claude-yolo-pro/

Addresses issue #48.

## Dev Log: 2025-07-09

### [enhancement-completed] Auth system overhaul and environment handling

**Problem**: Messy auth flags, poor environment handling, inconsistent Docker mounts.

**Solution**:
- Unified auth with `--auth-with` pattern (claude|api-key|bedrock|vertex)
- Proper environment var handling with `-e` flag
- Controlled auth directory mounting with explicit permissions
- Smart model name handling for each auth mode

**Technical**:
- Freed -v for Docker volume mounts (was conflicting with --vertex)
- Added model name translation for API key mode
- Implemented proper ARN generation for Bedrock
- Added environment detection for tools and auth status

**Result**: Clean auth system, proper env handling, secure mounts.

---

## Dev Log: 2025-07-08

### [enhancement-completed] Custom config directory and environment variable support

**Problem**: Users needed separate auth sessions for different projects and better environment variable handling.

**Root Cause**: Fixed path mounting made multi-project auth management difficult, no env var support in Docker mode.

**Solution**: Added `--config` flag for custom Claude config home and `-e` flag for environment variables.

**Implementation**:
- `--config ~/work-claude` creates and mounts custom config directory
- `-e NODE_ENV=dev` or `-e DEBUG` passes environment variables
- Fixed npm-global path handling for claude user
- Standardized mount paths to `/home/claude` instead of `/root`
- Environment variable naming: `CLAUDE_YOLO_*` → `CCYOLO_*`
- Auth isolation: unset conflicting auth variables per mode

**Benefits**:
- ✅ **Project isolation**: Separate auth sessions per project
- ✅ **Environment control**: Full env var support in Docker mode
- ✅ **Path consistency**: All mounts to `/home/claude`
- ✅ **Auth reliability**: No cross-contamination between auth modes

**Related**: Issues #46, #45 (configuration management)

**Status**: ✅ **COMPLETED**

---

## Issue Analysis: 2025-07-04

### [enhancement-analysis] Docker Compose configuration support

**Problem**: Command line arguments become unmanageable for complex setups with multiple volumes and environment variables.

**Current Pain Point**:
```bash
claude-yolo -v ~/.ssh:/root/.ssh:ro -v ~/Desktop/claude:/home/claude/.claude/ -v ~/.config/git:/home/claude/.config/git -v ../yolo-tools/scripts/barkme.sh:/home/claude/.local/bin/barkme.sh --continue
```

**Root Cause Analysis**:
1. **CLI limitations**: Long command lines are hard to edit, share, version control
2. **Multi-container needs**: Users want playwright services, MCP servers, other tools
3. **Team collaboration**: Complex setups need to be shared across team members
4. **Missing configuration hierarchy**: No project vs user vs local settings distinction

**Proposed Solution**: Docker Compose integration following Claude Code's settings pattern

**Configuration Hierarchy** (mirrors Claude Code's approach):
```
.claude/
├── claude-yolo.local.yml    # Project-local (gitignored)
├── claude-yolo.yml          # Project-shared (version controlled)
└── ~/.claude/claude-yolo.yml # User global
```

**Multi-container Support**:
```yaml
# .claude/claude-yolo.yml
version: '3.8'
services:
  claude:
    image: ghcr.io/thevibeworks/ccyolo:latest
    volumes:
      - ~/.ssh:/root/.ssh:ro
      - ${PWD}:${PWD}
    depends_on:
      - playwright
      - mcp-server

  playwright:
    image: mcr.microsoft.com/playwright:v1.40.0-focal
    ports: ["3000:3000"]

  mcp-server:
    image: custom/mcp-server:latest
    ports: ["8080:8080"]
```

**Implementation Requirements**:
1. **Auto-detection**: Check for compose files in precedence order
2. **Backward compatibility**: Keep CLI args for simple cases
3. **Multi-container orchestration**: Full Docker Compose integration
4. **Settings coexistence**: Respect existing `.claude/settings.json` handling

**Benefits**:
- ✅ **Manageable configs**: No more insane command lines
- ✅ **Team collaboration**: Share service definitions via git
- ✅ **Multi-container**: Enable complex development environments
- ✅ **Familiar patterns**: Follow Claude Code's settings hierarchy
- ✅ **Version control**: Compose files are easily tracked

**Related Issues**:
- Issue #24: Environment variable support (partially addresses)
- Issue #33: DevContainer support question (compose provides better solution)

**Status**: Analysis complete, ready for implementation

## Issue Analysis: 2025-06-23

### [bug-fixed] Root user (UID 0) handling in docker-entrypoint.sh

**Problem**: `sudo claude-yolo` fails with "usermod: UID '0' already exists" error.

**Root Cause**: Can't reassign existing UID 0 (root) to claude user.

**Security Fix**: Handle UID=0 and GID=0 independently to prevent root group assignment.

**Solution**: Use fallback UID/GID 1000 for proper file ownership with existing collision handling.

**Status**: ✅ **COMPLETED** - PR #22

---

## Issue Analysis: 2025-06-23

### [bug-fixed] Claude Code Review OIDC token authentication error

**Problem**: CI failing with "Invalid OIDC token" after changing permissions to write.

**Solution**: Added explicit `github_token: ${{ secrets.GITHUB_TOKEN }}` to force direct token auth.

**Cause**: Write permissions trigger GitHub App auth by default, but no App configured.

**Status**: ✅ **COMPLETED**

---

## Issue Analysis: 2025-06-23
### [enhancement-completed] Claude Code Review workflow simplification

**Problem**: Overcomplicated workflow with manual duplicate detection using GitHub CLI.

**Solution**: Adopted ChatGPT pattern with critical fixes:
- `pull_request_target` → enables secret access for `ANTHROPIC_API_KEY`
- Concurrency groups → automatic duplicate prevention
- Proper checkout ref → works for comment-triggered reviews
- Removed complex GitHub CLI duplicate detection logic

**Result**: 50% fewer lines, more reliable, follows GitHub best practices.

**Status**: ✅ **COMPLETED**

---

## Issue Analysis: 2025-06-23

### [enhancement-completed] Clean startup message redesign

**Problem**: Startup messages were excessively verbose (65+ lines) with poor UX.

**Solution**: Clean headers with color-coded auth status, transparent volume listing, consistent branding.

**Result**: 65+ lines → ~10 lines with essential info only.

**Status**: ✅ **COMPLETED**

---

## Issue Analysis: 2025-06-22

### [enhancement-completed] Script simplification

**Problems Fixed**:

1. **USE_NONROOT complexity eliminated**: Removed 50+ lines of unnecessary code
   - Always run as claude user (was already default behavior)
   - Removed dead root mode code path from docker-entrypoint.sh
   - Simplified UID/GID mapping logic

**Results**:
- ✅ Consistent trace syntax between local and Docker modes
- ✅ 50+ lines removed from docker-entrypoint.sh
- ✅ Always run as claude user for security and simplicity

**Status**: ✅ **COMPLETED**

---

## Issue Analysis: 2025-06-22

### [bug-fixed] Incorrect Claude CLI usage with redundant '.' directory argument

**Problem**: Throughout the codebase, Claude CLI was being used incorrectly with '.' as a directory argument.

**Root Cause**: Claude CLI doesn't take a directory argument. According to `claude --help`, Claude:
- Starts an interactive session by default
- Automatically works in the current working directory
- Takes `[prompt]` as an optional argument, not a directory path

**Issues Fixed**:
- `claude .` → `claude` (the '.' was being passed as a prompt, not a directory)
- `claude-yolo .` → `claude-yolo` (no directory argument needed)
- All help text examples showing incorrect usage patterns

**Files Updated**:
- **claude.sh**: Fixed 11 examples in help text
- **claude-yolo**: Fixed 4 examples in help text
- **All documentation**: Will need updating (README.md, CLAUDE.md, install.sh)

**Impact**: This explains why `--trace .` was showing version info instead of starting interactive mode - the '.' was being interpreted as a prompt argument to Claude.

**Status**: ✅ **COMPLETED** - Help text fixed, documentation needs updating

## Issue Analysis: 2025-06-22

### [enhancement-completed] Improved docker-entrypoint.sh environment detection

**Problem**: docker-entrypoint.sh incorrectly classified Dockerfile-installed files as "user-mounted" and provided poor environment information.

**Issues Fixed**:
1. **Incorrect file classification**: `.oh-my-zsh`, `.zshrc`, `.local`, etc. marked as "user-mounted" when installed by Dockerfile
2. **Poor environment detection**: Basic tool versions without context or organization
3. **Verbose logging noise**: All container-installed files logged as if user-mounted
4. **Missing tool information**: No detection of AWS CLI, GitHub CLI, Docker, etc. installed in container

**Solution Implemented**:
- **Smart file classification**: Distinguish Dockerfile-installed vs user-mounted files
- **Enhanced environment detection**: Show all development tools from Dockerfile (Python, Node.js, Go, Rust, AWS CLI, GitHub CLI, Docker)
- **Organized verbose output**: Categorized sections for Tools, Authentication, Configuration
- **Appropriate logging levels**: Container-installed files use `log_verbose`, user-mounted use `log_entrypoint`

**Technical Implementation**:
- Updated file classification in `/root/*` handling with explicit categories
- Enhanced `show_environment_info()` with structured tool detection
- Added authentication status detection (AWS, GCloud, GitHub tokens)
- Improved verbose logging organization with clear sections

**Results**:
- ✅ **Accurate classification**: Container vs user-mounted files properly identified
- ✅ **Comprehensive tool info**: All Dockerfile-installed tools detected and versioned
- ✅ **Clean verbose output**: Organized sections with relevant information
- ✅ **Reduced noise**: Container-installed files no longer logged as "user-mounted"

**Status**: ✅ **COMPLETED**

---

## Issue Analysis: 2025-06-22

### [enhancement-completed] Unified logging system implementation

**Problem**: Inconsistent logging patterns scattered throughout claude.sh and docker-entrypoint.sh with mixed approaches to verbosity control.

**Issues Fixed**:
1. **Inconsistent patterns**: Mix of `[ "$QUIET" != true ] && echo`, `[ "$VERBOSE" = true ] && echo`, direct echo
2. **Duplicate logic**: Repeated verbosity checks throughout both scripts
3. **Poor maintainability**: No centralized logging functions
4. **Inconsistent stderr usage**: Some logs to stdout, others to stderr

**Solution Implemented**:
- **Unified logging functions**: `log_info()`, `log_verbose()`, `log_error()`, `log_warn()`
- **Specialized functions**: `log_auth()`, `log_model()`, `log_proxy()`, `log_entrypoint()`
- **Consistent stderr routing**: All logs go to stderr, keeping stdout clean
- **Centralized flag handling**: Single point of verbosity control per script

**Technical Implementation**:
- Added 6 core logging functions to both scripts
- Migrated 33+ logging patterns in claude.sh to unified system
- Migrated 20+ logging patterns in docker-entrypoint.sh with argument-based detection
- Updated documentation across README.md, CLAUDE.md, CHANGELOG.md
- Maintained backward compatibility

**Results**:
- ✅ **Consistent API**: All logging through standardized functions
- ✅ **Clean migration**: Drop-in replacements for existing patterns
- ✅ **Proper flag handling**: Centralized QUIET/VERBOSE logic
- ✅ **Maintainable code**: Eliminated duplicate logging logic
- ✅ **Enhanced UX**: Clean, controllable output at all verbosity levels

**Status**: ✅ **COMPLETED**

---

## Issue Analysis: 2025-06-22

### [enhancement-completed] Clean up version and startup message verbosity

**Problem**: Current --version and startup messages are excessively verbose, poor UX.

**Issues Fixed**:
1. **--version chaos**: Shows full container startup + environment info + linking messages
2. **Startup noise**: 30+ lines of environment info, entrypoint messages, linking details
3. **Poor expectations**: Users expect clean, fast version info

**Solution Implemented**:
- **--version**: Clean local version only ("Claude Code YOLO v0.2.0")
- **--version --verbose**: Extended info including Claude CLI version via container check
- **Startup**: Two-line summary with key info:
  ```
  Claude Code YOLO v0.2.0 | Auth: OAuth | Working: /path/to/project
  Container: ccyolo-myproject-12345
  ```
- **Flags**: Added --quiet and --verbose for user control over output verbosity

**Technical Implementation**:
- Two-pass argument parsing: collect --verbose/--quiet flags first
- Conditional message display based on verbosity flags
- Docker entrypoint checks for --quiet/--verbose in arguments
- Clean auth method display mapping (claude → OAuth)

**Results**:
- ✅ **--version**: Single line output (was 30+ lines)
- ✅ **--version --verbose**: Extended info when needed
- ✅ **Startup**: Two-line summary (was verbose environment dump)
- ✅ **Control flags**: --quiet and --verbose work in both local and Docker modes

**Status**: ✅ **COMPLETED**

---

## Issue Analysis: 2025-06-22

### [enhancement-completed] Script simplification and consistency fixes

**Problem**: Inconsistent claude-trace syntax and unnecessary USE_NONROOT complexity.

**Solutions Implemented**:
- Fixed claude.sh:305 claude-trace syntax (removed "claude" argument)
- Removed USE_NONROOT variable and dead root mode code
- Simplified docker-entrypoint.sh by 50+ lines
- Always run as claude user for consistency

**Result**: Cleaner, more maintainable codebase with consistent behavior.

**Status**: ✅ **COMPLETED**

---

## Issue Analysis: 2025-06-22

### [issue-analysis] claude.sh and docker-entrypoint.sh complexity review

**Problems Identified**:

1. **Inconsistent claude-trace syntax**:
   - claude.sh:305 (local): `--run-with claude .` ❌
   - claude.sh:648 (docker): `--run-with .` ✅

2. **USE_NONROOT unnecessary complexity**:
   - Always set to `true` in Docker mode (line 512)
   - Root mode code path is dead code (lines 246-275 in docker-entrypoint.sh)
   - Adds 100+ lines of UID/GID mapping, symlink creation
   - No real benefit since we always use non-root anyway

3. **Cursor bot was wrong**:
   - Current docker-entrypoint.sh logic is actually correct
   - Transforms: `--run-with .` → `--run-with --dangerously-skip-permissions .`
   - Bot confused about argument order

**Solutions**:
- Fix local mode claude-trace syntax (remove "claude")
- Remove USE_NONROOT entirely, always run as claude user
- Simplify docker-entrypoint.sh by 50+ lines

**Status**: Analysis complete

---

## Issue Analysis: 2025-06-22

### [bug-critical] Argument parsing infinite loop in claude-yolo

**Problem**: Cursor bot detected critical bugs in claude-yolo argument parsing.

**Root Cause Analysis**:

**Bug 1 - Infinite Loop**: Lines 84-89 in parse_args() missing `shift` statements:
```bash
--inspect)
    inspect_container  # ❌ Missing shift - infinite loop
;;
--ps)
    list_containers   # ❌ Missing shift - infinite loop
;;
```

**Bug 2 - Duplicate Handling**: Lines 122-137 duplicate parse_args() logic:
```bash
# Main script also handles --inspect/--ps directly
case "$1" in
--inspect) inspect_container ;;  # ❌ Duplicate of parse_args
--ps) list_containers ;;         # ❌ Duplicate + no exit
```

**Impact**:
- Infinite loop when using `--inspect` or `--ps`
- `--ps` shows containers but continues to exec claude.sh
- Mixed options like `claude-yolo --inspect -v ~/foo:/bar` silently ignore -v
- Inconsistent behavior between direct calls and mixed arguments

**Technical Details**:
- **Flow Issue**: parse_args() calls inspect_container() → exits, but missing shift causes loop
- **Design Flaw**: Two separate parsing paths with different behaviors
- **Silent Failures**: Some argument combinations work, others don't

**Status**: Critical - requires immediate fix

---

## Issue Analysis: 2025-06-22

### [problem-discovered] GitHub CLI auth fails in containers

**Problem**: Mounting `~/.config/gh/` doesn't work for GitHub CLI authentication in containers.

**Root Cause**: Modern `gh` uses secure keyring storage instead of plain text files:
- **Host**: Tokens stored in macOS Keychain/Linux Secret Service/Windows Credential Manager
- **Container**: No keyring access, auth fails even with mounted config directory
- **Split State**: Config files present but tokens inaccessible

**Technical Details**:
```bash
# Host auth state:
~/.config/gh/config.yml     # Configuration
~/.config/gh/hosts.yml      # May contain tokens OR keyring references
System Keyring              # Actual tokens (secure storage)

# Container reality:
/root/.config/gh/config.yml # ✅ Mounted successfully
/root/.config/gh/hosts.yml  # ✅ Mounted but may reference unavailable keyring
No System Keyring          # ❌ DBus/keyring services not available
```

**Why This Matters**: Current codebase has complete auth system for Claude/AWS/GCloud but GitHub CLI missing.

**Immediate Impact**: Cannot create PRs or manage GitHub repos from within containers.

**Solutions Research**:
1. **Environment Variable**: `GH_TOKEN="ghp_xxx"` - simple, headless-friendly
2. **Insecure Storage**: `gh auth login --insecure-storage` on host, then mount works
3. **Token Injection**: `echo $TOKEN | gh auth login --with-token` in container
4. **Mount Strategy**: Add explicit GitHub CLI auth mounting to claude.sh

**Status**: Research complete, need implementation decision.

---

## Issue Analysis: 2025-06-22

### [enhancement] Controlled auth directory mounting

**Problem**: Symlinking all /root/* was too broad and risky.

**Better approach**: Explicit, controlled mounts with proper permissions:
```bash
# claude.sh mounts:
~/.claude → /root/.claude          # read-write (auth tokens)
~/.config → /root/.config:ro       # read-only (XDG tools)
~/.aws → /root/.aws:ro            # read-only
~/.ssh → /root/.ssh:ro            # read-only
~/.gitconfig → /root/.gitconfig:ro # read-only

# docker-entrypoint.sh:
- Symlinks specific directories to /home/claude
- Sets XDG_CONFIG_HOME=/root/.config
- Maintains controlled access list
```

**Benefits**:
- ✅ Security: Read-only where appropriate
- ✅ XDG compliance: Entire .config dir for gh/gcloud/etc
- ✅ Explicit: Clear what's accessible
- ✅ Safe: No unexpected file exposure

**Status**: -> **IMPLEMENTED**

### [enhancement-implemented] Consolidate auth options to --auth-with pattern

**Problem**: Auth flags conflict with common conventions (-v for volumes vs Vertex).

**Current mess**:
- `-c/--claude` → Claude app (OAuth)
- `-a/--api-key` → Anthropic API
- `-b/--bedrock` → AWS Bedrock
- `-v/--vertex` → Google Vertex AI (blocks -v for volumes!)

**Solution**: Single `--auth-with` parameter:
```bash
claude.sh --auth-with vertex .     # Explicit auth method
claude.sh -v ~/.ssh:/root/.ssh .   # -v now free for volumes
```

**Implementation**:
1. ✅ Added `--auth-with METHOD` parsing in claude.sh
2. ✅ Kept old flags for backward compatibility (with deprecation warnings)
3. ✅ Freed up `-v` for volume mounting (Docker convention)
4. ✅ Updated claude-yolo to use `-v` instead of `--mount`

**Benefits**:
- ✅ Follows Docker convention (-v for volumes)
- ✅ Cleaner, extensible auth interface
- ✅ No more flag conflicts
- ✅ Better CLI UX

**Status**: ✅ **IMPLEMENTED**

### [enhancement-implemented] Generalized config mounting

**Problem**: Hardcoding each tool's config mount doesn't scale.

**Root cause**: Mount to /root, run as claude user -> symlink hell.

**Initial Proposal**: Mount entire ~/.config, use XDG standards.

**Implemented Solution**: Added flexible volume mounting via `-v` argument in claude-yolo.

```bash
# New usage - users can mount any config they need:
claude-yolo -v ~/.gitconfig:/root/.gitconfig .
claude-yolo -v ~/.ssh:/root/.ssh:ro .
claude-yolo -v ~/tools:/tools -v ~/data:/data .

# Implementation in claude-yolo:
- Parse -v/--mount arguments, collect in array
- Pass to claude.sh via CLAUDE_EXTRA_VOLUMES env var
- claude.sh adds these volumes to Docker run command
```

**Benefits**:
- ✅ **Flexible**: Mount any config/directory as needed
- ✅ **Familiar**: Uses Docker's -v syntax
- ✅ **Secure**: Users control what to expose
- ✅ **Extensible**: No hardcoded tool list to maintain

**Result**: Zero maintenance. New tools work via explicit mounting.

**Status**: ✅ **IMPLEMENTED** - Added -v/--mount support to claude-yolo

## Issue Analysis: 2025-06-22

### [bug-fixed] --trace flag doesn't pass --dangerously-skip-permissions in YOLO mode

**Problem**: `claude-yolo --trace .` fails to add `--dangerously-skip-permissions` to the claude command.

**Root Cause Found**:
- In `claude.sh:562`, when `--trace` is used, the command was incorrectly constructed as:
  ```bash
  claude-trace --include-all-requests --run-with .
  ```
- **Missing `claude` command**: Should be `claude-trace --include-all-requests --run-with claude .`

**Two-Part Fix Implemented**:

1. **Fixed command construction** in `claude.sh:562`:
   ```bash
   claude-trace --include-all-requests --run-with claude .
   ```

2. **Enhanced argument injection** in `docker-entrypoint.sh`:
   ```bash
   elif [ "$cmd" = "claude-trace" ]; then
       # claude-trace --include-all-requests --run-with claude [args]
       # Inject --dangerously-skip-permissions after "claude"
       while parsing args; do
           if [ "${args[$i]}" = "--run-with" ] && [ "${args[$((i+1))]}" = "claude" ]; then
               new_args+=("--run-with" "claude" "--dangerously-skip-permissions")
           fi
       done
   ```

**Result**:
- Input: `claude-yolo --trace .`
- Command: `claude-trace --include-all-requests --run-with claude .`
- Executed: `claude-trace --include-all-requests --run-with claude --dangerously-skip-permissions .`

**Status**: ✅ **FIXED** - Two-part fix ensures proper command structure and flag injection

---

### [enhancement] Make dev tool installation more flexible

**Problem**: All dev tools are baked into Dockerfile, requiring full image rebuild for new tools.

**Current State**:
- Tools installed in Dockerfile:92-117 (gh, delta, claude, claude-trace)
- Static installation makes customization inflexible
- Image size grows with every tool added
- No runtime tool management

**Solution Options**:

#### Option 1: Runtime Package Installation
```bash
# Environment-driven installation in entrypoint
CLAUDE_INSTALL_PACKAGES="gh,terraform,kubectl"
```
Pros: Maximum flexibility, smaller base image
Cons: Slower startup, network dependency, caching complexity

#### Option 2: Tool Manifest System
```yaml
# .claude-tools.yml in project
tools:
  - gh
  - terraform
  - kubectl
```
Pros: Project-specific tools, version control
Cons: Added complexity, manifest management

#### Option 3: Layered Image Approach
```dockerfile
FROM thevibeworks/ccyolo:base
RUN install-tool gh terraform kubectl
```
Pros: Docker-native, cacheable layers
Cons: Multiple image variants, registry complexity

#### Option 4: Package Manager Integration
```bash
# In entrypoint, detect and install via various PMs
[ -f requirements.txt ] && pip install -r requirements.txt
[ -f package.json ] && npm install -g $(jq -r '.globalDependencies[]' package.json)
```
Pros: Leverages existing ecosystem patterns
Cons: Multiple package manager complexity

**Recommendation**: Start with Option 1 (runtime installation) with intelligent caching.

---

### [enhancement] Inconsistent authentication handling for dev tools

**Problem**: While Claude auth is seamlessly handled via ~/.claude mounting, other dev tools require manual auth setup inside the container.

**Current Auth State**:
- ✅ **Claude**: Auto-mounted via `~/.claude` → `/root/.claude` → `/home/claude/.claude` (symlink)
- ✅ **AWS**: Auto-mounted via `~/.aws` → `/root/.aws` → `/home/claude/.aws` (symlink)
- ✅ **Google Cloud**: Auto-mounted via `~/.config/gcloud` → `/root/.config/gcloud` → `/home/claude/.config/gcloud` (symlink)
- ❌ **GitHub CLI**: Requires manual `gh auth login` or token pasting into `/home/claude/.config/gh/`
- ❌ **Docker Hub**: No auth mounting for `docker login`
- ❌ **Terraform**: No auth mounting for `.terraform.d/credentials`
- ❌ **NPM**: No auth mounting for `.npmrc`

**Impact**: Inconsistent developer experience - some tools work seamlessly, others require manual setup.

**Solution Options**:

#### Option 1: Expand Auto-Mounting
```bash
# In claude.sh, add more auth directories
[ -d "$HOME/.config/gh" ] && DOCKER_ARGS+=("-v" "$HOME/.config/gh:/root/.config/gh")
[ -f "$HOME/.npmrc" ] && DOCKER_ARGS+=("-v" "$HOME/.npmrc:/root/.npmrc")
[ -d "$HOME/.docker" ] && DOCKER_ARGS+=("-v" "$HOME/.docker:/root/.docker")
[ -d "$HOME/.terraform.d" ] && DOCKER_ARGS+=("-v" "$HOME/.terraform.d:/root/.terraform.d")
```
**Pros**: Consistent with current approach, minimal complexity
**Cons**: Hard-coded tool list, doesn't scale

#### Option 2: Generic Config Directory Mounting
```bash
# Mount entire config directories
DOCKER_ARGS+=("-v" "$HOME/.config:/root/.config")
DOCKER_ARGS+=("-v" "$HOME/.local:/root/.local")
```
**Pros**: Catches all XDG-compliant tools automatically
**Cons**: Over-broad mounting, potential security concerns

#### Option 3: Selective Config Mounting with Detection
```bash
# Auto-detect and mount known auth files/dirs
AUTH_PATHS=(
    ".config/gh"     # GitHub CLI
    ".docker"        # Docker Hub
    ".terraform.d"   # Terraform
    ".npmrc"         # NPM
    ".pypirc"        # PyPI
    ".cargo"         # Rust Cargo
)
```
**Pros**: Balanced approach, extensible list
**Cons**: Requires maintenance of auth path list

#### Option 4: Environment Variable Auth Pass-through
```bash
# Pass auth tokens as environment variables
[ -n "$GH_TOKEN" ] && DOCKER_ARGS+=("-e" "GH_TOKEN=$GH_TOKEN")
[ -n "$DOCKER_PASSWORD" ] && DOCKER_ARGS+=("-e" "DOCKER_PASSWORD=$DOCKER_PASSWORD")
[ -n "$NPM_TOKEN" ] && DOCKER_ARGS+=("-e" "NPM_TOKEN=$NPM_TOKEN")
```
**Pros**: Secure, doesn't require file system access
**Cons**: Token-based only, doesn't work for OAuth flows

**Recommendation**: Combine Option 3 (selective mounting) with Option 4 (env var pass-through) for comprehensive auth support.

**Files Affected**:
- `claude.sh:354-376` (current auth mounting logic)
- `docker-entrypoint.sh:91-127` (symlink creation for claude user)

---

### [enhancement-resolved] Multiple Claude instances workflow

**Original Problem**: Users wanted multiple Claude instances in same project without container name conflicts.

**Original Goal Misunderstanding**: We thought users wanted shared containers, but they actually just wanted **multiple simultaneous instances**.

**Simple Solution Implemented**:
- **Reverted to process-based naming**: `claude-code-yolo-${CURRENT_DIR_BASENAME}-$$`
- **Keep `--rm` for auto-cleanup**: Each instance gets its own container
- **No complexity needed**: Each process gets unique container name via `$$`

**Result**:
```bash
# Terminal 1:
claude-yolo .  # → claude-code-yolo-myproject-12345

# Terminal 2:
claude-yolo .  # → claude-code-yolo-myproject-67890

# Both run simultaneously, both auto-cleanup
```

**Why This Works Better**:
- ✅ **Simple**: No shared state, no daemon logic, no container reuse
- ✅ **Isolated**: Each Claude instance in its own container
- ✅ **Clean**: Containers auto-remove with `--rm`
- ✅ **Scalable**: Run as many instances as needed

**Key Insight**: Sometimes the simplest solution (unique names per process) is better than complex shared container architecture.

**Status**: ✅ **RESOLVED** - Ultra-simple solution implemented

---

### [enhancement-completed] Container inspection shortcuts

**Problem**: Container inspection workflow was cumbersome - required multiple steps to access running containers.

**Original Workflow Pain Points**:
1. **Manual discovery**: Must run `docker ps` → find container → copy name
2. **Multi-step access**: `docker exec -it <name> /bin/zsh` → `su - claude` to get proper user context

**Solution Implemented**: Added inspection shortcuts to `claude-yolo` wrapper

**Features Added**:
- `claude-yolo --inspect`: Auto-find and enter container as claude user
- `claude-yolo --ps`: List all containers for current project
- **Smart selection**: Auto-select single container, prompt for multiple
- **Project-aware**: Only shows containers matching current directory pattern

**Implementation Details**:
```bash
# Container discovery by pattern
CONTAINER_PATTERN="claude-code-yolo-${CURRENT_DIR_BASENAME}-"
find_project_containers() {
    docker ps --filter "name=$CONTAINER_PATTERN" --format "{{.Names}}" 2>/dev/null
}

# Smart container selection
if [ $num_containers -eq 1 ]; then
    # Auto-select single container
    exec docker exec -it "$container" gosu claude /bin/zsh
else
    # Prompt user to choose from multiple
    echo "Multiple containers found for this project:"
    # ... interactive selection
fi
```

**User Experience**:

**Before** (painful):
```bash
docker ps                                    # Find container
docker exec -it claude-code-yolo-proj-12345 /bin/zsh  # Enter container
su - claude                                  # Switch to proper user
```

**After** (one command):
```bash
claude-yolo --inspect                       # Auto-find + auto-su to claude user
```

**Multiple Container Support**:
```bash
claude-yolo --inspect

Multiple containers found for this project:
  1) claude-code-yolo-myproject-12345 (Up 5 minutes)
  2) claude-code-yolo-myproject-67890 (Up 2 minutes)

Select container to inspect (1-2): 1
Entering container claude-code-yolo-myproject-12345 as claude user...
```

**Files Modified**:
- `claude-yolo`: Enhanced from simple 22-line wrapper to 75-line tool with container management
- Added help system with `claude-yolo --help`

**Status**: ✅ **COMPLETED** - Issue #4 resolved
