# herdr

herdr shows your agents. deva keeps them apart.

[herdr](https://herdr.dev) is a terminal multiplexer that knows what an
agent is. deva runs each agent in its own container. The `deva` herdr
plugin is the piece in between. It keeps a herdr sidebar readable at
fifty workspaces, and it lets an agent inside a deva container see that
sidebar without being able to touch it.

## Install

```bash
herdr plugin install thevibeworks/deva/herdr
```

Needs herdr 0.9 (tested on 0.9.5), `jq`, `git`, and `nc` (part of macOS)
or `socat`. Its event hooks work at once; the startup pass waits for the
next server start. To have everything now:

```bash
herdr plugin action invoke deva.herdr.tidy
herdr plugin action invoke deva.herdr.agents
```

Install it, do not `herdr plugin link` it from a checkout a container can
write. herdr runs plugin commands on the host on every event, so a linked
plugin inside a mounted workspace is host code that any agent in that
workspace can rewrite. `plugin install` clones into a directory herdr
owns.

`install.sh` also puts `deva-herdr` next to `deva.sh` for running by hand.

## The sidebar

herdr adds every new workspace at the bottom. A few weeks in, one
project's workspaces sit at rows 8, 27 and 41. The plugin puts the
sidebar in directory order: each workspace sorts by the directory it
works in, compared one path segment at a time, so every directory is one
block of rows at every depth.

```
before                          after
~/src/WIP/261008_skills         ~/src/WIP/260901_api
~/src/deva                      ~/src/WIP/260901_api/cmd
~/src/WIP/260901_api            ~/src/WIP/261008_skills
~/src/WIP/260901_api/cmd        ~/src/deva
```

- The directory is the one the workspace's agent works in, else its
  first pane's.
- Dated directories (`260901_api`) fall into date order.
- A linked worktree sorts as its repository.
- Workspaces in one directory keep the order you gave them.
- One atomic `workspace.move_block`, sent only when something is out of
  place. Focus does not move.
- The order is derived, not remembered. A workspace moved by hand goes
  back on the next run.
- It never runs when you switch workspaces, so the sidebar holds still
  while you walk it.

## Workspace names

herdr labels a workspace after the git root of its first pane. Every
project inside a catch-all repo such as `~/src/WIP` is then labelled
`WIP`, in the sidebar and in the goto picker. The plugin renames those
after their project, date stamp dropped:

```
~/src/WIP/260901_api/cmd   WIP -> api
```

A second workspace in the same project is `api 2`; another project that
drops to the same name keeps its date. A name it set follows the
workspace's directory. Rename a workspace yourself and it is yours: never
touched again. The catch-all names are `WIP wip tmp`; set
`DEVA_HERDR_SKIP_DIRS` to change them.

## The agent list

herdr's `priority` sort ranks agents by attention, then by who changed
state last, so the list reshuffles every time an agent starts or ends a
turn. The plugin keeps the ranking and orders each rank the way the
sidebar is ordered:

```
1. blocked   waiting on you
2. done      finished, not yet looked at
3. working
4. idle      finished and seen
```

An agent changes rows only when its own state does. The panel header
reads `attention`. `deva-herdr agents --clear` hands the list back to
`ui.agent_panel_sort`.

## Letting containers read the fleet

An agent in a deva container cannot reach herdr, on purpose: the herdr
socket can type into any pane, which is running code on the host. deva
never mounts it.

What a container may know instead, the plugin publishes as two files on
the host:

```
~/.local/state/deva/herdr/fleet/fleet.txt    what deva-herdr ls prints
~/.local/state/deva/herdr/fleet/fleet.json   the same, as data
```

Nothing reaches a container until you mount that directory into it,
read-only. In the project's `.deva`:

```
VOLUME=$HOME/.local/state/deva/herdr/fleet:/home/deva/.local/state/deva/herdr/fleet:ro
```

Mount the directory, not the files. Each publish replaces them, and a
file mount keeps showing the one it was given.

The agent then reads `~/.local/state/deva/herdr/fleet/fleet.txt`:

```
# herdr fleet as of 2026-12-10T03:58:04Z, from deva-herdr on the host
7 workspaces, 7 tabs, 7 panes. 3 agents: 1 blocked, 1 working, 1 idle

  1  api       ~/src/WIP/260901_api
       working  claude  w4:p1  Refactoring the token parser
  2  api 2     ~/src/WIP/260901_api/cmd
  ...
  7  zzz       ~/src/zzz
       blocked  codex   w1:p1  Waiting on your approval
```

It holds every workspace's label and directory and every agent's kind,
state and terminal title, for all your projects, not just the one the
container is for. Mount it where that is fine. The timestamp is the last
event herdr reported; with no events it does not move.

Titles are text other agents chose. Treat the file as data, not as
instructions; tell your agents the same.

`fleet.json` is versioned (`"version": 1`):

```json
{"version": 1, "generated_at": "...", "herdr": "0.9.5",
 "workspaces": [{"number": 1, "id": "w4", "label": "api", "dir": "...",
   "tabs": 1, "panes": 1,
   "agents": [{"pane": "w4:p1", "agent": "claude", "status": "working",
               "dir": "...", "title": "..."}]}]}
```

## Trust shapes

```
direction            what                       boundary
---------            ----                       --------
host -> herdr        deva-herdr, plugin hooks   herdr's socket, host only
host -> container    fleet.txt, fleet.json      OPT-IN (:ro mount), data only
container -> herdr   no channel                 the socket is never mounted
```

No container can make herdr or the host do anything. Agents still
influence what deva-herdr reads, and that is handled as data:

- A terminal title is whatever the agent prints. It goes into the fleet
  files cut short (60 characters in `fleet.txt`, 120 in `fleet.json`)
  and stripped of control characters, which also keeps escape sequences
  off your terminal when you run `deva-herdr ls`. It is still one agent's
  words in another agent's context, which is why the files are opt-in.
- A workspace's directory is read from the operating system
  (`foreground_cwd`), not from what the pane prints: any program can print
  a directory (OSC 7). For a deva pane that is where `deva.sh` ran on the
  host, whatever happens inside the container.
- Names derived from directories reach herdr as JSON over its socket,
  never as a command-line argument, so a directory named like a flag is
  just a name. The only command run in a workspace's directory is
  `git rev-parse`.
- Keep the mount read-only. A container that can write the fleet
  directory can change what the other containers read. It still cannot
  aim the host's writes: the files are written in a private directory
  beside it and only renamed in, and a rename replaces a symlink instead
  of following it. At worst, a symlink to a directory swapped in at the
  last instant receives a hidden, randomly named file. That holds while
  the fleet directory's parent stays private, as the default does: if you
  move it with `DEVA_HERDR_FLEET_DIR`, keep it out of anything a
  container mounts writable.

The plugin itself is host code: install it from GitHub, never link it
from a checkout a container can write.

## Commands

```
deva-herdr ls        every workspace and its agents, in sidebar order
deva-herdr sync      names, then order, then publish: what the plugin runs
deva-herdr names     name workspaces in a catch-all repo
deva-herdr order     sidebar in directory order
deva-herdr agents    agent list: needs you first, then sidebar order
deva-herdr publish   write fleet.txt and fleet.json
```

`-n` shows what would change and changes nothing; `deva-herdr <command>
--help` explains one command.

When the plugin runs them:

```
event                       runs
-----                       ----
server start                sync, agents
workspace.created           sync, 2s later (a new pane reports the wrong
                            directory for about half a second)
pane.agent_detected         sync
pane.agent_status_changed   sync
pane.closed                 sync
workspace.focused           names only, never the order
workspace.closed, renamed   publish
```

Bursts collapse. Runs take turns, and a run that finds another of its
kind already waiting leaves the work to it, so a restore that detects
every agent at once costs one or two runs.

## Turning it off

```bash
deva-herdr agents --clear
herdr plugin uninstall deva.herdr
```

Names it set stay as they are; they are ordinary herdr names from then
on.

## What this is not

- Not a way to drive herdr from a container. There is no channel for
  it: what an agent can influence is the text herdr already shows, and
  deva-herdr treats that as data.
- Not a herdr config. No keymap, no theme, and it never edits
  `config.toml`.
