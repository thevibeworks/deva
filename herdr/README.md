# deva for herdr

herdr shows your agents. deva keeps them apart.

```bash
herdr plugin install thevibeworks/deva/herdr
```

- The sidebar in directory order: a project's workspaces together, its
  repo's next to them.
- Workspaces in a catch-all repo named after their project, not `WIP`.
- The agent list: needs you first, then sidebar order. No reshuffle on
  every turn.
- The fleet published as two files a deva container can read through a
  read-only mount. The herdr socket never enters a container.

Install it, do not link it from a directory a container can write: herdr
runs these commands on the host.

`deva-herdr` is the whole plugin, POSIX sh plus `jq`. `herdr-plugin.toml`
says when it runs. Docs: <https://docs.deva.sh/herdr/>
