# Changelog

All notable changes to deva.sh will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.21.0] - 2026-12-26

### Added
- **agy (Google's Antigravity CLI) in the image (#574).** Pinned as
  `AGY_VERSION` on its own layer and tracked by `make versions-pin` and
  `make versions-up` like every other agent CLI. It is not on npm: the
  image fetches the release tarball from
  `google-antigravity/antigravity-cli` directly. It is installed
  read-only, in a versioned dir behind `~/.local/bin/agy`, because agy's
  self-updater has no off switch and replaced a pinned 1.5.13 with 1.5.15
  about 40s into a session; against a directory it cannot write it logs
  `skipping update` and the pin holds. An empty `AGY_VERSION` builds
  without it. Image only: there is no `deva.sh agy` yet.
- **`deva.sh opencode --trace` (#566).** cctrace has had an opencode
  profile since 0.38; deva still refused the flag.

### Changed
- **Agent CLI pins refreshed.** v0.20.0 shipped Claude Code 2.1.302,
  which predates Fable 5.2 (2.1.321), the permission and sandbox security
  fixes in 2.1.323, and Opus 5.6 and Sonnet 5.6 (2.1.354). Now 2.1.358.
  Also Codex 0.180.0, Gemini CLI 0.74.1, Grok CLI 1.0.116, Kimi Code
  2.11.0, opencode 1.19.6, pi 1.12.0, dsh 0.3.0-rc.4, cursor
  2026.12.23-045d656, agy 1.6.4, cctrace 0.55.1, ccx v0.19.0, Go 1.27.5,
  delta 0.25.0, Playwright 1.66.1, CloakBrowser wrapper 0.6.5, Kimi
  WebBridge v2.1.0.
- **CloakBrowser held below 0.7.0.** From 0.7.0 its installer refuses to
  run without a license key, which would fail the cloak image build.

### Fixed
- **The documented dsh command works.** Bare `deva.sh dsh` has always
  exited with `--profile <name> is required`, because dsh has no default
  mode. The docs now show `headless` and `web`.
- **Traces survive the container (#566).** Since cctrace 0.41 traces go to
  `~/.local/share/cctrace` and not to `.cctrace/` in the workspace. deva
  did not mount it, so `--trace --rm` deleted the trace on exit, while the
  docs said it was kept. Traced runs now mount the host's store; a `-v` of
  your own at that path still wins.

## [0.20.0] - 2026-10-17

### Changed
- **Agent CLI pins refreshed (#569).** `deva:latest` had shipped Claude
  Code 2.1.232 since 2026-08-14, which predates the releases that added
  Fable 5.1 (2.1.257), Opus 5.5 (2.1.280), Sonnet 5.5 (2.1.284) and
  Haiku 5.5 (2.1.293). Now 2.1.302. Majors in the same refresh: Kimi
  Code 0.36.0 -> 2.2.0, pi 0.84.1 -> 1.3.0, Kimi WebBridge v1.11.5 ->
  v2.0.24; also Codex 0.163.0, Gemini CLI 0.64.0, Grok CLI 1.0.62,
  opencode 1.19.3, dsh 0.2.0-rc.2, cctrace 0.53.0, ccx v0.18.0, cursor
  2026.10.16-e3cb207, Go 1.27.2, Playwright 1.64.1. The installer smoke
  test launched every agent and checked its auth wiring on these pins.

### Fixed
- **An empty Cursor pin skips Cursor instead of failing the build
  (#567).** `install-agent-tooling.sh` guarded the pin with `:?`, which
  rejects empty as well as unset, so a host that could not reach
  cursor.com failed the whole image build. Empty now logs the skip.

### Removed
- **portless trace route.** cctrace 0.41 dropped portless support, so deva
  no longer registers the `cctrace` alias or announces
  `https://cctrace.localhost`; the trace UI URL (announced, opened, and
  exported into the container as `DEVA_TRACE_UI_URL` for the statusline
  chip) is now plain `http://127.0.0.1:<port>`, matching the loopback-only
  publish (`DEVA_TRACE_URL` still overrides). `DEVA_TRACE_PORTLESS` is
  gone, and so is the host-side env `PORT` honoring that existed for the
  portless router: a stray `PORT` in the shell no longer hijacks which
  host port the trace UI publishes on; deva always probes from 9317.

## [0.19.0] - 2026-08-14

### Changed
- Layered help (#554): `--help` is now a one-screen summary (agents,
  commands, common flags, examples) instead of the 130-line wall;
  the full reference moved to `deva.sh help all`, and every
  management command answers `deva.sh <cmd> --help` (also
  `deva.sh help <cmd>`) with its own usage. Launch-path help
  (`deva.sh claude --help`) still shows the global summary and
  `-- --help` passthrough to the agent is untouched.
  scripts/test-help-surface.sh pins the routing (24 asserts)

### Added
- Cursor CLI (cursor-agent) as the 9th agent: `deva.sh cursor` (#557).
  Pin story solved without the installer: cursor.com/install hardcodes
  the version and has no pin hook, but the download URL is
  deterministic, so the image fetches
  downloads.cursor.com/lab/<CURSOR_CLI_VERSION>/linux/<arch>/… directly
  and lays it out installer-style under
  ~/.local/share/cursor-agent/versions/; the write bit is then stripped
  from that tree, which starves the CLI's silent startup self-update
  (updaters fight pins). Version format is YYYY.MM.DD-hash; `make
  versions-up`/`versions-pin` resolve latest by parsing the installer
  script (new cursor-installer registry type). Default `oauth` keeps
  state in the per-agent config home only — deliberately NO host
  ~/.cursor autolink or fallback mount: that dir is the Cursor IDE's
  state (worktrees, per-project chats), and macOS keeps CLI auth in
  the keychain, so there is nothing portable to carry in; first login
  runs in-container (`cursor-agent login`, NO_OPEN_BROWSER=1 prints
  the URL). Two canonical entries on Linux: `.cursor` (cli-config,
  projects) + `.config/cursor` (auth.json — the file store keeps auth
  there even when config lands in `.cursor`). `--auth-with api-key`
  passes CURSOR_API_KEY env-only, mounts nothing, blank-overlays
  auth.json. YOLO via `--force`; only the `cursor-agent` bin is linked
  (the official installer also squats `agent` — too generic for a
  container with nine CLIs). scripts/test-cursor-auth.sh (16 asserts).
  `--trace` rejected until cctrace ships a cursor profile
- dsh (deepseek-ai/deepseek-harness, DeepSeek's official agent harness,
  launched 2026-08-13) as the 8th agent: `deva.sh dsh` (#556). One
  dot-dir — everything persists under `~/.dsh` (`$DSH_HOME`, pinned by
  deva; the issue's `~/n` worry was a docs misread): .credentials.yaml,
  settings.yaml, profiles/, skills/. Default `credentials` mounts
  `~/.dsh` writable; `--auth-with api-key` passes DEEPSEEK_API_KEY as
  env and mounts nothing — dsh reads env BEFORE .credentials.yaml
  (reverse of pi), so the injected key always decides billing and no
  blank overlay is needed; for the same reason a host key is scrubbed
  from credentials-mode runs. Unattended posture via
  DSH_PERMISSION_MODE=danger-full-access (env is the only switch; dsh
  scrubs DSH_* from project env, so only deva's injection counts).
  No updater to neutralize (plain npm distribution, no phone-home).
  Skills interop free of charge: dsh reads ~/.agents/skills +
  <project>/.agents/skills, the dirs deva already wires for claude.
  Plugin/marketplace surface deliberately not wired (manifest format
  in flux pre-launch). Pinned hard: @deepseek-ai/dsh@0.1.0-rc.6
  (DSH_VERSION) — developer preview, every bump is a potential break;
  nightly-images tracks drift. scripts/test-dsh-auth.sh (13 asserts).
  `--trace` rejected until cctrace ships a dsh profile
- pi (earendil-works/pi, the minimal multi-provider agent harness by
  badlogic) as the 7th agent: `deva.sh pi` (#552). One dot-dir —
  everything persists under `~/.pi/agent/` (auth.json, sessions,
  settings, trust.json); default `oauth` mounts `~/.pi` writable
  (tokens auto-refresh in place, first login via in-app `/login`);
  `--auth-with api-key` passes the set provider env keys
  (ANTHROPIC/OPENAI/GEMINI/XAI/OPENROUTER) and mounts nothing —
  pi's auth.json outranks env keys, so the blank overlay guards the
  default path. pi has no permission system by design (its security
  doc: run it in a container); deva passes `--approve` for the one
  interactive gate (project trust) and sets PI_SKIP_VERSION_CHECK=1
  since the image pins `@earendil-works/pi-coding-agent`
  (PI_CODING_AGENT_VERSION). `--trace` rejected until cctrace ships
  a pi profile
- Stable trace URL via portless (vercel-labs): when the `portless` CLI
  is on the host, `--trace` registers/refreshes the `cctrace` alias
  for the published UI port and announces the routed URL — the live
  UI and `/dashboard` are always at `https://cctrace.localhost`
  regardless of which port the run landed on. Best-effort no-op
  without portless; `DEVA_TRACE_PORTLESS=0` disables. A host `PORT`
  env is also honored as the publish port (portless-wrapped runs),
  and `DEVA_TRACE_URL` still overrides the announced URL outright.
  `DEVA_TRACE_UI_URL` (the host-reachable UI URL) is now exported
  into every traced container on create and reattach — contract for
  the claude-code-statusline trace chip, which can't derive the host
  port from container-side env (#547)
- KIMI_WEBBRIDGE_VERSION as a managed pin: `make versions-up` and
  `make versions-pin` resolve Kimi WebBridge from
  cdn.kimi.com/webbridge/latest/version.json (no npm package; same
  out-of-registry pathway as the cloakbrowser wrapper). No build
  consumes the pin yet — #543 bakes WebBridge into the cloak image
  (#544)
- opencode (opencode.ai) as the 6th agent: `deva.sh opencode` (#541).
  First XDG-native agent — auth/config persist across three nested
  canonical entries (`.config/opencode`, `.local/share/opencode`,
  `.local/state/opencode`) instead of one dot-dir; cache stays
  container-local. Default `oauth` mounts the trio (auth.json carries
  the subscription); `--auth-with api-key` passes `OPENCODE_API_KEY`
  and mounts nothing. Container-is-the-sandbox via `OPENCODE_PERMISSION`
  (opencode is already allow-by-default in-workspace); autoupdate off,
  image pins `opencode-ai` (OPENCODE_VERSION). `--trace` rejected until
  cctrace ships an opencode profile (thevibeworks/cctrace#89)

### Changed
- `make versions-up` is now the whole pin flow: builds core, main,
  rust, and cloak at latest upstream, writes versions.env from the
  exact versions built (no post-build re-fetch race), and opens the
  pin PR on chore/version-pins-refresh; PR=0 keeps the bump local
  (#538)
- README core-value section rewritten around operator outcomes —
  full-speed YOLO, host out of vendor code's reach, explicit boundary,
  identity as a launch flag, official CLIs stock, zero workflow tax
  (#536)

## [0.18.2] - 2026-08-04

### Changed
- README restyled around the core value — the container is the sandbox,
  mounts are the contract; 190 -> ~80 lines, bilingual
  (README.zh-CN.md), animated terminal hero SVG echoing deva.sh (#533)
- Agent CLI pins refreshed: cctrace 0.25.1, codex 0.146.0, gemini-cli
  0.53.0, grok 0.2.114, kimi-code 0.30.0 (#517)

### Fixed
- `--trace` UI dead on arrival with cctrace >= 0.36: its default port
  moved 9317 -> 8722, so the container bound 8722 while deva published
  9317 and the poll-then-open never connected. All four traced agent
  commands now pin `cctrace --port 9317`, which also keeps existing
  containers' 9317 mappings valid (#547)
- False "created without the trace port" warning on every traced
  reattach under `HOST_NET=true`: host networking makes `-p` a docker
  no-op and `docker port` permanently empty. Trace plumbing now
  detects host networking (skips the publish, announces
  `http://127.0.0.1:9317` directly, checks `NetworkMode` on reattach);
  the real-mismatch warning now names the container and the exact
  `deva rm` command (#547)
- Workspace context injection no longer dirties tracked memory files:
  the container block used to be appended to `AGENTS.md` and
  `.claude/CLAUDE.md` on every launch — phantom git diffs, committed
  container context lying to host-side agents, and a circular-import
  double-load. It now lands in `CLAUDE.local.md` (Claude Code's
  native local memory file) plus a deva-owned `AGENTS.md` only when
  the workspace has none (codex/grok/kimi/opencode read plain
  AGENTS.md; their override variants shadow team files). Both are
  auto-added to `.git/info/exclude`; legacy injected blocks are
  stripped on next launch and marker-only files removed (#548)

## [0.18.1] - 2026-07-28

### Fixed
- Intermittent `env: 'claude': Permission denied` at container start
  (#506): `usermod -u` chowns the home tree with the top-level dir last,
  so a transient error while walking live host mounts inside home left
  `/home/deva` at the build UID with mode 750 — untraversable for the
  remapped user. The entrypoint now chowns `$DEVA_HOME` itself explicitly
  (non-recursive) after the UID remap. Latent since 5807889; the 7511464
  whitelist fixed subdirs but never the home dir itself.

## [0.18.0] - 2026-07-27

### Added
- `DEVA_AUTH_TAG` container env (#496): the auth tag deva already computes
  for container naming (`auth-default` | `auth-file-<stem>` |
  `api-key-<last4>` | `env`) is now exported into every container.
  Credentials files carry no identity (tokens rotate), so the tag is the
  only stable in-container handle for WHICH account a session runs as.
  First consumer: claude-code-statusline — account chip plus per-account
  cache scoping, so multi-account `--auth-with` runs stop sharing one
  quota/profile cache under the shared `~/.claude`.

## [0.17.0] - 2026-07-27

### Added
- kimi agent (Moonshot Kimi Code CLI, #455): `deva.sh kimi` launches the
  official `@moonshot-ai/kimi-code` CLI like claude/codex/gemini/grok.
  `oauth` default (device-code `/login`, mounts `~/.kimi-code`) and
  `api-key`. kimi reads no API key from the shell — its only shell channel
  is the `KIMI_MODEL_*` family — so api-key mode maps `KIMI_CODE_API_KEY`
  onto `KIMI_MODEL_{NAME,API_KEY,PROVIDER_TYPE,BASE_URL}` (default model
  `k3`, coding endpoint `https://api.kimi.com/coding/v1`; override with
  `DEVA_KIMI_MODEL` / `DEVA_KIMI_BASE_URL`). The key is synthesized
  in-memory, never written to `config.toml`, so api-key mode mounts no
  `~/.kimi-code` and nothing lands on disk. Unlike grok, kimi's npm bin is
  a plain symlink (no self-update trampoline), so no binary-pinning guard
  is needed. `KIMI_CODE_VERSION` pinned at 0.28.0 through versions.env,
  Makefile, Dockerfile(+rust), version-pins/upgrade/update scripts,
  ci/nightly/release workflows; tests added (release-utils registry,
  version-upgrade mock, install-tooling, and `test-kimi-auth.sh`).
- cloak authenticated-session support (#456): composable pieces for logging
  into sites inside the stealth browser. The session persists via a host
  profile dir (`~/.config/deva/cloak-profile` -> Chromium `userDataDir`,
  auto-mounted for either path below) so a login done once survives container
  removal.
  - Interactive login over VNC: on OrbStack/native Linux the host reaches the
    container directly, so the agent starts `x11vnc` on the `:99` display on
    demand and you connect at the container IP -- no flag, no port publish.
  - `--cloak-vnc` (`DEVA_CLOAK_VNC=1`): Docker-Desktop fallback that publishes
    the VNC display on a host-loopback port (there the container IP is not
    routable). Auto-generates a VNC password (printed once) unless
    `DEVA_CLOAK_VNC_PASSWORD` is set; the published port is fixed at container
    create. Independent of `--cloak-browser`.
  - `--cloak-browser` (`DEVA_CLOAK_BROWSER=1`): an always-on CloakBrowser
    daemon (`cloak-browserd`) holds one headed, persistent browser on the
    cloak display with a loopback CDP endpoint. The agent drives it via
    `connectOverCDP(CLOAK_CDP_ENDPOINT)` -- the same live browser, not a
    throwaway. Starts post-UID-remap in docker-entrypoint so profile files
    match the mounted host owner.
  Documented in the `deva-cloak` skill.
- cloak profile (#456): `deva.sh -p cloak <agent>` runs agents in a new
  image (`Dockerfile.cloak`, extends `:rust`) with CloakBrowser stealth
  Chromium, headed on Xvfb `:99` + openbox. The Chromium binary is baked
  at build time (hermetic, auto-update off); `CLOAKBROWSER_WRAPPER_VERSION`
  in versions.env pins the wrapper and thereby Chromium. Ships the
  `deva-cloak` skill (keyed off `DEVA_CLOAK=1`), `make build-cloak` /
  `test-cloak` targets, a paths-filtered `cloak-image.yml` CI workflow,
  and release pushes `:cloak` / `:vX.Y.Z-cloak` tags. cloak is an auxiliary
  image on its own cadence: nightly skips it (that layer holds no agent
  CLIs) and the release cloak job is non-gating (`continue-on-error`, not
  in the `release` job's `needs`) — a ~200MB Chromium bake per arch must
  never hold the GitHub Release hostage.

### Fixed
- `--trace` launch killed by `cp: cannot create regular file
  '/usr/local/share/ca-certificates/cctrace-mitm.crt': File exists` (#414):
  the persistent-container flow runs the entrypoint's `setup_trace_ca`
  concurrently — once in PID 1 (`docker run -d ... tail -f /dev/null` boot)
  and once in the `docker exec` entrypoint that starts the agent — and GNU
  cp creates the destination `O_EXCL`, so the loser of the race died under
  `set -e`. The CA install is now serialized with `flock` and skips the
  copy when the installed cert is already current. The first cut of the
  flock subshell ended on `[ "$VERBOSE" = "true" ] && echo`, whose failed
  test became the subshell's exit status and `set -e` killed every
  non-verbose traced launch right after the banner; the subshell now
  exits 0 explicitly.
- image/tag precedence: a `.deva` config file setting `DEVA_DOCKER_TAG`
  (or `DEVA_DOCKER_IMAGE`) silently overrode the real environment and made
  CLI `-p` a no-op — `deva.sh -p cloak` with a config `DEVA_DOCKER_TAG=rust`
  launched rust, and even `DEVA_DOCKER_TAG=cloak deva.sh ...` was clobbered
  back to the config value. Precedence is now environment > config files >
  `-p` profile > default, with explicit CLI `-p` beating a config-file tag.
  Guarded by `scripts/test-image-precedence.sh` in CI.
- `--dry-run` pulled images and rewrote the resolved tag: `check_image` ran
  unconditionally, so a dry run could fetch a multi-GB image and, when the
  requested tag was missing, its availability fallback rewrote
  `DEVA_DOCKER_TAG` — reporting a tag the user never asked for. Resolution
  is what `--dry-run` reports; availability is a launch-time concern.
- `deva.sh` exited silently when docker rejected a `.deva` mount (#484):
  "Creating persistent container: <name>" and nothing else. Under
  `set -euo pipefail` a failing command-substitution assignment aborts at
  the assignment, so `docker_exit=$?` and the whole error block below it
  were dead code on the one path they exist for. docker's own stderr now
  surfaces.
- `update-version-pins.sh` aborted the whole sweep when a single registry
  fetch failed (same `set -e` assignment trap), and skipped rewriting
  `versions.env` when nothing moved — leaving the heredoc round-trip guard
  unexercised on exactly the runs where every fetch failed.

## [0.16.0] - 2026-07-14

### Added
- `deva-tmux` (#412): tmux interaction is now a built-in module instead of
  loose scripts. One in-container CLI, two transports — `ssh` (default:
  authenticated, reboot-durable, runs the host's tmux client so there is
  no client/server protocol coupling) and `socat` (fallback: the old
  unauthenticated TCP daemon, kept for hosts without sshd, loud warning
  every start). Both land the host server on `/tmp/host-tmux.sock`, so
  `tmux-bridge` (Layer 2) and `htmux` muscle memory work unchanged.
  Container->host stays opt-in: `deva.sh --host-tmux` mounts `~/.ssh`
  read-only and passes `DEVA_HOST_USER`; without it the baked CLI is
  inert. Host-side lifecycle moved where it belongs: `deva.sh tmux setup`
  authorizes your key by writing your own `authorized_keys` (killing the
  in-container docker-mount write from the #406 draft), `deva.sh tmux
  host-daemon start|stop|status` manages the socat fallback, `deva.sh
  tmux doctor` diagnoses the host side. `deva-bridge-tmux` is now a compat
  shim. Verified live against a real host: both transports, bridge
  lifecycle, native client + Layer 2 through the forwarded socket.

## [0.15.0] - 2026-07-14

### Added
- `--auth-with` bare names (`claude-max.credentials.json`, no slash) resolve
  against the agent config home (`~/.config/deva/<agent>/`) as a named
  credentials store; CWD checked first for compat. Provisioning a missing
  bare name creates it in the store (#417)
- Selective tool upgrade: `make versions-up ONLY=cctrace` upgrades one
  tool (comma list supported) while everything else stays pinned to
  versions.env (#419)
- cctrace installs in its own Docker layer in both images, with its ARG
  declared adjacent — a cctrace-only bump no longer rebuilds the npm
  agent layer or (rust image) the Playwright layer (#419)
- `--trace` for codex and grok via cctrace client profiles (#418).
  `deva codex --trace -- exec "..."` / `deva grok --trace -- -p "..."`
  wrap the agent with `cctrace <client> --no-open --`; always MITM capture
- Container-scoped CA trust for traced sessions (#414): the entrypoint
  installs the cctrace MITM CA into the container system store when
  `DEVA_TRACE=1` and removes it on the next non-traced start. Covers
  subprocesses and tools that ignore the CA env vars; never touches the
  host trust store
- Container names embed the agent CLI version from the image label:
  `deva--claude-v2.1.204--auth-file-max--proj..hash`. Persistent
  containers pin old images; a CLI bump now creates a distinct container
  instead of silently attaching a stale CLI to the same config home.
  Label-less images keep the bare agent name (#420)
- Traced sessions publish the cctrace live UI to the host loopback:
  free port probed from 9317, `Trace UI: http://127.0.0.1:<port>` printed
  before the TUI starts, and the host browser opens the moment the UI
  answers (poll-then-open; `DEVA_TRACE_OPEN=0` disables). Attaching to a
  persistent container created without the port warns instead (#425)

### Fixed
- `--` contract: deva-level flags (`--trace`, `--auth-with`) are now
  interpreted only before `--`; everything after passes to the agent CLI
  verbatim. `deva claude --trace -- --resume` traces; `deva claude --
  --trace --resume` passes `--trace` through to claude as its own flag.
  Previous behavior silently intercepted flags from both sides (#427)

### Changed
- cctrace pin bumped 0.4.0 -> 0.11.0 (client profiles, shape-first
  categorization, `view --serve`)

## [0.14.1] - 2026-07-13

### Added
- `--auth-with` provision mode: passing a non-existent credentials file
  path now offers to create it via interactive TUI login instead of
  erroring. The container runs with the file bind-mounted; after exit
  deva validates and reports the captured credentials (subscription type,
  expiry), or removes the placeholder on abort. Combine with `-Q --rm`
  for a clean one-shot provisioning flow.
## [0.14.0] - 2026-07-10

### Added
- `skills/deva-clean`: Claude Code skill for mount-safe workspace disk
  cleanup. `scripts/triage.sh` (read-only, deterministic) maps bind
  mounts from /proc/mounts, git-triages local worktrees for unpushed or
  uncommitted work via live ls-remote + merge ancestry, and emits a
  tiered dry-run plan; SKILL.md layers the judgment calls and gates
  execution behind explicit approval (#401)
- `grok` agent: xAI's official Grok CLI (npm `@xai-official/grok`) as the
  fourth first-party agent (#403). `deva.sh grok` runs it YOLO-style
  (`--always-approve`) in the standard container shape. Auth: `oauth`
  (default, mounts `~/.grok`; in-container first login via
  `grok login --device-auth`) or `api-key` (`XAI_API_KEY`). api-key mode
  mounts no `~/.grok` at all: grok's credential priority (`model.api_key` >
  `model.env_key` > session token > `XAI_API_KEY`) means anything a mounted
  config carries could outrank — and bill instead of — the exported key.
  Grok's npm launcher resolves `~/.grok/bin/grok` (its self-update dir)
  before the packaged binary, so the image moves the real binary to
  `~/.local/bin` and drops `~/.grok/bin` — a host-mounted `~/.grok`,
  possibly holding a macOS binary, can never shadow the container CLI.
  The reverse is guarded with container-local tmpfs over `~/.grok/bin` and
  `~/.grok/downloads` whenever a host dir is mounted there: in-container
  `grok update` cannot write Linux binaries into the host install. Pin:
  `GROK_CLI_VERSION` in `versions.env`, label
  `org.opencontainers.image.grok_cli_version`, wired through make/CI/
  nightly/release version plumbing
- Proxy-aware builds and version resolution (#407): host
  `HTTP(S)_PROXY` forwarded to `docker build` via BuildKit predefined
  ARGs with localhost (and authenticated `user:pass@localhost`) proxies
  rewritten to `host.docker.internal` plus an explicit
  `--add-host host.docker.internal:host-gateway` mapping for native
  Linux Engine; npm version
  resolution goes straight to registry.npmjs.org instead of honoring
  `.npmrc` mirror overrides, degrading to warn-and-fallback on registry
  outages; proxy credentials are redacted from all build/version logs
- `llms.txt` (#409): agent-legible repo front door — what deva is, the
  four agents, install, and curated docs entry points in one fetch

### Fixed
- Three-agent drift (#409): docs site front page, mkdocs description,
  and `deva.sh --help` all said Codex/Claude/Gemini after Grok shipped
- Nightly image builds retry apt fetches (`Acquire::Retries 3`) instead
  of dying on transient mirror syncs, and the workflow now asserts all
  four published nightly manifests actually resolve — a green run with
  an unpullable tag is a lie (#409)

## [0.13.0] - 2026-07-07

### Changed
- Replace claude-trace (@mariozechner/claude-trace) with cctrace
  (thevibeworks/cctrace) as the `--trace` backend. cctrace is a
  TLS-intercepting proxy that captures all Anthropic traffic
  (messages, OAuth, usage/credits, MCP), not just `/v1/messages`,
  and works on both npm and native-binary Claude installs. Trace
  logs and HTML snapshots land in `.cctrace/` inside the workspace
  mount. Version pin renamed `CLAUDE_TRACE_VERSION` ->
  `CCTRACE_VERSION`; image label renamed to
  `org.opencontainers.image.cctrace_version`
- Install bun system-wide at `/usr/local/bin/bun` (real binary via
  `BUN_INSTALL=/usr/local`) instead of a symlink into `/root/.bun`
  that non-root users could not execute. cctrace is compiled with it
  at image build into a standalone binary at
  `~/.local/bin/cctrace` (no bun needed at runtime)

### Added
- Docker build DNS preflight checks and tunable build args
- `deva.sh sessions` / `deva.sh insight` / raw `ccx` passthrough
  commands routed through deva.sh
- Container context generated dynamically into `.claude/CLAUDE.md`
  and `AGENTS.md` (replaces the stale checked-in copy)

### Fixed
- Statusline data dir no longer hard-coded into containers;
  state defaults to `~/.claude/statusline`, ending split-brain
  quota caches between host and container (#388)
- `CCX_VERSION` build-arg was never passed to image builds (dead
  `ATLAS_CLI_VERSION` wiring); released images silently pinned ccx
  from Dockerfile ARG defaults instead of versions.env
- `--debug` output no longer crashes on empty `USER_VOLUMES`
  under `set -u` on bash < 4.4 (#397)
- Stale `lroolle/ccx` mocks in the version-upgrade test that
  failed CI at HEAD since the ccx migration

### Docs
- Request Tracing section for `--trace`/cctrace in advanced-usage
- Codex `--browser-mcp` clarifications: runs an isolated
  in-container Chromium; the desktop Chrome plugin is host-only
  and cannot be mounted into the container (#397)

## [0.12.0] - 2026-05-27

### Added
- `deva status` command: Docker-native workspace inspection showing
  containers, categorized mounts (workspace/config/bridge/user),
  agent homes, and health checks. Flags: `-g` global, `--verbose`
  for env vars
- Agent context injection: deva.sh writes container-awareness
  instructions to `.claude/CLAUDE.md` and `AGENTS.md` before agent
  start. Dynamic content (Docker socket, ephemeral mode). Replace
  semantics on each startup. Sentinel markers for recovery
- `scripts/test-status-helpers.sh` (22 tests) and
  `scripts/test-workspace-context.sh` (25 tests)

### Changed
- Replace atlas-cli (lroolle/atlas-cli) with ccx (thevibeworks/ccx)
  as the session viewer. Binary renamed `atl` -> `ccx`. Skill
  installed from `.skill` zip archive
- `deva status` replaces the old session-file-only implementation
  with `docker inspect` queries for live container state

## [0.11.0] - 2026-05-22

### Added
- `scripts/tmux-bridge` vendored from upstream smux (commit 95bf0b6, MIT) for layer-2 agent-to-agent communication over tmux panes: read/type/keys/label/envelope/doctor
- `tmux-bridge` installed at `/usr/local/bin/tmux-bridge` in container images; composes with existing `deva-bridge-tmux` (layer 1, kernel boundary)
- `scripts/THIRD_PARTY_LICENSES/smux-LICENSE` and `scripts/tmux-bridge.VENDORED` provenance metadata pinning upstream commit + SHA256
- `docs/tmux-bridge-agent-comms.md` explaining the two-layer bridge composition, read-before-act guard, and socket detection order
- CI smoke test exercising the full `tmux-bridge` CLI surface (list/name/resolve/read/type/read-guard) against an ephemeral tmux server inside the built image
- Codex `--browser-mcp` wiring for Playwright MCP sessions on the rust image profile
- `scripts/test-container-slug.sh` regression coverage for the `deva--agent--auth--slug..hash` container naming format
- `tests/version-upgrade.sh` fake-Docker coverage for `versions-up` build argument routing

### Fixed
- deva no longer adds a redundant project-local `.claude` child bind mount on top of the workspace mount
- startup now rejects recursive child bind mounts that simply rebind a subtree already covered by a parent bind mount
- shared agent tooling installs now switch out of inaccessible working directories before pinned atlas go-install fallback
- `claude-trace` installs are now pinned instead of silently following the latest npm publish
- atlas-cli installs now honor `ATLAS_CLI_VERSION` exactly instead of drifting to upstream `latest`
- user-specified `.agents` mounts no longer collide with deva's shared-agent mount
- Docker installer smoke no longer fails on npm self-upgrade or Playwright headless-shell path changes

### Changed
- default Makefile builds now use pinned tool versions; `versions-up` remains the explicit upgrade path
- Rust image rebuild paths now forward the selected agent CLI versions instead of silently reinstalling Dockerfile defaults
- `versions` and `versions-up` now treat Makefile defaults as defaults instead of forcing them as fake "latest" overrides
- persistent container names now include agent, auth tag, workspace slug, and shape hash to avoid cross-auth/container-shape reuse
- `versions-up` now builds the stable core image and uses it as the Rust image base, matching `make build-rust-image`

## [0.10.0] - 2026-03-24

### Added
- Claude `--chrome` integration: auto-mount host Chrome profile Extensions and bridge socket into container
- `DEVA_CHROME_PROFILE_PATH`, `DEVA_CHROME_USER_DATA_DIR`, `DEVA_HOST_CHROME_BRIDGE_DIR` config knobs
- `build-core` and `build-rust-image` Makefile targets for faster incremental builds
- `scripts/install-agent-tooling.sh` shared agent install script for base and rust images
- Custom images guide (`docs/custom-images.md`)
- CI smoke tests for Chrome mount assembly and entrypoint bridge symlink

### Fixed
- Bridge dir resolution now matches Node.js `os.tmpdir()` order (macOS `/var/folders/` before `/tmp`)
- `image_ref()` in installer and deva.sh now handles full image refs with embedded tags and digests
- Removed dead entrypoint fallback env vars (`DEVA_CHROME_HOST_SOCKET_PATH`, `DEVA_CHROME_HOST_TMPDIR`)

### Changed
- Dockerfile split into `agent-base` (stable) + `final` (volatile) stages for better layer caching
- `Dockerfile.rust` now inherits `agent-base` and runs its own agent install, making it self-contained
- Default tool versions pinned in Dockerfiles and Makefile

## [0.9.2] - 2026-03-11

### Added
- `LICENSE` with the standard MIT license text
- `SECURITY.md` with private vulnerability reporting guidance
- `CONTRIBUTING.md` with the repo workflow, local checks, and release rules
- `docs/` guide set for quick start, internals, philosophy, authentication, advanced usage, and troubleshooting
- `mkdocs.yml`, `docs/index.md`, and GitHub Pages workflow for publishing the docs site at `docs.deva.sh`
- scheduled `nightly-images.yml` workflow that publishes fresh nightly container tags without minting semver releases

### Fixed
- Claude `--auth-with api-key` now forwards `ANTHROPIC_AUTH_TOKEN` and `ANTHROPIC_BASE_URL`
- Non-default auth no longer moves live host credential files out of the way; it overlays the default credential path with a safe placeholder instead
- `--dry-run` no longer mutates config homes through autolink or scaffold writes
- Copilot `--dry-run` no longer starts the local proxy as a side effect
- Config-home fan-out skips loose credential files, backup files, VCS junk, and `.DS_Store`
- Auth-specific persistent containers now include the agent in the name suffix, avoiding cross-agent reuse with the wrong env or mounts
- `install.sh` now installs the full current agent set, including Gemini and `shared_auth.sh`
- `install.sh` now reuses a prebuilt local image instead of blindly pulling, so CI smoke no longer depends on registry auth
- release and nightly container workflows now resolve tool versions through the same script, and release no longer invents a local commit inside Actions

### Changed
- Rewrote `README.md` into a deva.sh front page with a real docs index and sharper OSS positioning
- CI now builds the MkDocs site so Pages breakage gets caught before merge
- Updated `workflows/RELEASE.md` to use `deva.sh` as the source of truth for version bumps

## [0.9.1] - 2026-01-09

### Fixed
- **CRITICAL**: docker-entrypoint.sh UID/GID remapping broken since commit 5807889 (2025-12-29)
  - Fixed selective `find -maxdepth 1 -user root` approach that skipped `.npm-global`, `.local`, etc.
  - Implemented explicit whitelist approach for container-managed directories
  - Prevents "env: 'claude': Permission denied" errors on container startup
  - See docs/UID-GID-HANDLING-RESEARCH.md for industry patterns analysis
- GitHub workflows updated for deva rebrand
  - release.yml: Fixed IMAGE_NAME from `ccyolo` to `deva`
  - release.yml: Updated to modify `deva.sh` instead of `claude.sh`
  - release.yml: Added rust profile build and push
  - ci.yml: Updated tests to use `deva.sh` instead of `claude.sh`
  - scripts/version-check.sh: Updated to check `deva.sh` version
- install.sh: Updated branding to "deva Multi-Agent Environment"

### Added
- Comprehensive UID/GID handling research document (docs/UID-GID-HANDLING-RESEARCH.md)
  - Industry patterns from VS Code DevContainers, Jupyter, fixuid, and production best practices
  - Comparison matrix of 6 different UID/GID handling approaches
  - Validation that runtime UID fixing is legitimate for dev containers
- Developer log documenting the UID/GID fix investigation (docs/devlog/20260108-docker-uid-permission-fix.org)
- docker-entrypoint.sh: Improved execution order (setup_nonroot_user before ensure_agent_binaries)
- `.deva.example` - Reference config file demonstrating all supported directives (VOLUME, ENV, PROFILE, etc.)

### Changed
- GitHub release workflow now builds both base and rust profile images
- Release notes now document both image profiles (base and rust)

## [0.9.0] - 2026-01-08

### Added
- **tmux bridge**: Connect container tmux client to host tmux server via TCP bridge
  - `deva-bridge-tmux-host` (host-side) and `deva-bridge-tmux` (container-side)
  - Build tmux 3.6a from source with SHA256 verification
  - Documented as privileged host bridge in AGENTS.md
- **Gemini agent support**: Add `agents/gemini.sh` for Google Gemini CLI
- **Docker-in-Docker auto-mount**: `/var/run/docker.sock` auto-mounted with `--no-docker` opt-out
- **Version management**: `scripts/version-upgrade.sh` and `scripts/release-utils.sh`
- **Build resilience**: Use `gh api` instead of `curl` to avoid GitHub rate limits

### Fixed
- docker-entrypoint.sh: usermod error handling for mounted volumes (no longer fatal under set -e)
- Dockerfile: explicit chmod 755 for script permissions (fixes execute-only bug)

### Changed
- Environment variables for tmux bridge use `DEVA_BRIDGE_*` prefix

## [0.7.0] - 2025-09-18 - **BREAKING: MAJOR REBRAND & REFACTOR**

**Claude Code YOLO → deva.sh Multi-Agent Wrapper**

This release transforms claude-code-yolo from a Claude-specific wrapper into **deva.sh** - a unified multi-agent wrapper supporting Claude Code, OpenAI Codex, and future coding agents.

### Added
- **Multi-Agent Architecture**: Pluggable agent system with `agents/claude.sh` and `agents/codex.sh` modules
- **Unified Dispatcher**: `deva.sh` as the main entry point with agent selection via first argument (`deva.sh codex`)
- **Project-Scoped Container Management**:
  - `deva.sh --ps` lists all deva containers for current project
  - `deva.sh --inspect` / `deva.sh shell` with fzf picker for multi-container attach
  - Container naming: `deva-<agent>-<project>-<pid>`
- **Enhanced Config System**:
  - `--config-home` / `-H` mounts entire auth directories (`.claude`, `.codex`) into `/home/deva`
  - New `.deva` / `.deva.local` config files with legacy `.claude-yolo*` support
  - `CONFIG_HOME` environment propagation to agents
- **Agent-Specific Safety**: Auto-injection of safety flags (`--dangerously-skip-permissions` for Claude, `--dangerously-bypass-approvals-and-sandbox` for Codex)
- **Codex OAuth Protection**: Strips conflicting `OPENAI_*` env vars when `.codex/auth.json` is mounted

### Changed
- **BREAKING**: `deva.sh` replaces `claude.sh` as the primary interface
- **BREAKING**: Docker image changed to `ghcr.io/thevibeworks/deva` (was `ghcr.io/thevibeworks/ccyolo`)
- **BREAKING**: Container user path changed from `/root` to `/home/deva`
- **Backward Compatibility**: `claude-yolo` → `deva.sh claude` shim maintained
- **Deprecation Warnings**: `claude.sh` and `claudeb.sh` now warn before forwarding to `deva.sh`

### Migration Guide
```bash
# Old workflow
claude.sh --yolo -v ~/.ssh:/root/.ssh:ro

# New workflow
deva.sh claude -v ~/.ssh:/home/deva/.ssh:ro

# Or use the shim (warns but works)
claude-yolo -v ~/.ssh:/home/deva/.ssh:ro
```

This release implements the complete vision from #98 - a Docker-first multi-agent wrapper that preserves YOLO ergonomics while enabling polyglot AI toolchains.

## [0.6.0] - 2025-09-16

### Added
- GitHub Copilot authentication mode (`--auth-with copilot` / `--copilot`) with automatic proxy launch in local and YOLO runs.
- Model auto-discovery from the Copilot proxy, with clear logging when defaults are injected.


## [0.5.1] - 2025-08-28

### Changed
- Updated Claude Code base version to 1.0.95 with new features:
  - /todos command to list current todo items
  - /memory command now allows direct editing of imported memory files
  - Individual slash command arguments ($1, $2, $3) like shell scripts
  - argument-hint frontmatter for slash commands (e.g., `[pr-number] [priority] [assignee]`)
  - MCP output warnings when responses exceed token limits (10k warning, 25k max)
  - Configurable MCP output limit via MAX_MCP_OUTPUT_TOKENS environment variable
  - Vertex AI support for global endpoints
  - SDK: Add custom tools as callbacks

## [0.5.0] - 2025-08-27

### Added
- Project-specific config file support (`.claude-yolo` in project root)
- OAuth token authentication method (`--oat`, experimental)
- Full configuration reference file (`.claude-yolo.full`)
- Environment variable expansion support (`${VAR:-default}`)
- Sensitive environment variable masking (API keys, tokens, secrets)
- `--host-net` option for Docker networking
- Configuration display in startup output

### Changed
- Updated Claude Code base version to 1.0.93
- Unified model aliasing system across all authentication methods
- Improved environment and volume parsing
- Enhanced security with controlled mounts and permissions
- Simplified example config file
- Streamlined release workflow through claude-yolo

### Fixed
- Critical security issues with config file handling
- Environment variable display formatting
- Volume mount permissions and validation

### Security
- Mask sensitive values in environment variable output
- Enhanced config file validation and security checks

## [0.4.3] - 2025-07-21

### Changed
- Updated Claude Code base version to 1.0.54 with latest features:
  - Hooks: UserPromptSubmit hook, PreCompact hook
  - Custom slash commands: argument-hint frontmatter, restored namespacing
  - Shell: In-memory snapshots for better file operation reliability
  - Search (Grep) tool redesigned with enhanced parameters
  - MCP: server instructions support, enhanced tool result display
  - @-mention file truncation increased from 100 to 2000 lines
  - New /export command for conversation sharing
  - /doctor command for settings file validation
  - Progress messages for Bash tool based on command output
  - --append-system-prompt now works in interactive mode
  - Vim mode navigation improvements (c, f/F, t/T commands)
  - Fixed config file corruption with atomic writes

## [0.4.2] - 2025-07-10

### Changed
- Migrate repository from lroolle to thevibeworks org

## [0.4.1] - 2025-07-08

### Changed
- Expand ~ to $HOME in release command for Docker compatibility
- Make Claude cmd configurable in release workflow
- Update Claude version to 1.0.44 and improve release flow

## [0.4.0] - 2025-07-08

### Added
- Unified `--auth-with` pattern for authentication method selection
- Environment variable pass-through with `-e` flag support
- Custom config directory support
- Controlled mount security with proper read-only handling

### Changed
- Complete auth system refactor with proper model handling
- Docker architecture: moved to `/home/claude` for better permissions
- Environment variable standardization: `CLAUDE_YOLO_*` → `CCYOLO_*`
- Streamlined docker-entrypoint.sh with improved error handling

### Fixed
- Docker permission issues with auth file handling
- Security improvements with controlled mounts

## [0.3.0] - 2025-07-02

### Changed
- Streamlined Docker image build process
- Updated npm global installation path
- Enhanced CI pipeline with release workflow and version check
- Improved container registry configuration

## [0.2.6] - 2025-06-24

### Fixed
- Makefile registry inconsistency with ghcr.io default image

## [0.2.5] - 2025-06-25

### Changed
- Add note on `CLAUDE_CONFIG_DIR` and fix gcloud config symlink in entrypoint

## [0.2.4] - 2025-06-23

### Added
- Unified logging system for improved UX
- Clean output by default showing only authentication method
- Verbose mode displays model selection, proxy configuration, and debug info

### Fixed
- Argument parsing infinite loop in claude-yolo for --inspect and --ps options
- Duplicate argument handling causing inconsistent behavior with mixed options
- claude-trace --run-with syntax (removed unnecessary "claude" argument)
- Container shortcuts now properly exit after --ps command

### Changed
- Consolidated all claude-yolo argument parsing through single parse_args() function
- Enhanced claude-trace argument injection for proper --dangerously-skip-permissions placement
- Improved logging organization
- Updated documentation with logging capabilities and examples

### Performance
- Docker build caching in GitHub Actions (dual GHA + registry cache strategy)

## [0.2.3] - 2025-06-23

### Added
- Dynamic fallback UID/GID selection for root users

### Fixed
- Handle UID 0 (root user) case in docker-entrypoint.sh
- Add explicit github_token to claude-code-review action
- Handle UID=0 and GID=0 independently for security

### Changed
- Simplify root user handling with hardcoded 1000 fallback
- Remove redundant comments in UID/GID handling
- Run Claude review once per PR and on manual trigger

### Performance
- Docker build caching improvements in GitHub Actions

### Documentation
- Update logs and changelog for issue #19 caching fix
- Clarify root cause and solution for UID 0 handling
- Add OIDC token fix to dev log

## [0.2.2] - 2025-06-23

### Added
- Docker image update to ghcr.io with fallback to Docker Hub
- Note when falling back to Docker Hub image in installer

### Fixed
- Set shellcheck to error severity to prevent CI blocking

### Documentation
- Improve usage examples across all documentation

## [0.2.1] - 2025-06-23

### Fixed
- Move shellcheck to CI workflow, remove from release

## [0.2.0] - 2025-06-23

### Added
- --verbose flag to show environment info and pass to Docker

## [0.1.0] - 2025-06-21

### Added
- Initial release of Claude Code YOLO Docker wrapper
- Dual-mode architecture: Local mode (default) and YOLO mode (Docker)
- Support for 4 authentication methods:
  - Claude App OAuth (`--claude`, `-c`)
  - Anthropic API Key (`--api-key`, `-a`)
  - AWS Bedrock (`--bedrock`, `-b`)
  - Google Vertex AI (`--vertex`, `-v`)
- Full development environment in Docker image:
  - Ubuntu 24.04 base
  - Python 3.12, Node.js 22, Go 1.22, Rust
  - Development tools: git, docker, aws, jq, ripgrep, fzf
  - Claude CLI and claude-trace pre-installed
- Automatic `--dangerously-skip-permissions` in YOLO mode
- Non-root user support with UID/GID mapping
- Authentication file mounting and permission handling
- Proxy support with automatic localhost translation
- Model alias system for easy model selection
- Docker socket mounting option (disabled by default)
- Shell access to container (`--shell`)
- Request tracing support (`--trace`)
- Dangerous directory detection with user confirmation prompt
- Quick install script for one-line setup
- Standalone `claude-yolo` script for convenient access
- Prefixed logging with `[claude.sh]` for better identification
- Updated documentation with claude-trace integration details

### Security
- Container isolation for safe execution
- Directory access limited to current working directory
- Non-root execution inside container
- Docker socket mounting disabled by default
- Warning system for dangerous directories (home, system directories)
