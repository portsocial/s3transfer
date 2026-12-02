---
name: mise
description: Maintain s3transfer's mise-managed tool versions, lockfile, and tasks, or diagnose tool resolution in coding-agent shells.
---

# mise for s3transfer

- Start from the root `mise.toml`. Use its versions of Buf, Dart, Flutter, Go, and npm when working on this repository. For commands in a non-interactive shell, use `mise exec -- <command>` so the project selects the toolchain. `mise which <tool>` identifies the executable when troubleshooting.
- Read the defining configuration and any task scripts, included files, or hooks before running a task in an unfamiliar checkout. Treat `mise trust` as authorization to run configuration-controlled code and leave the approval to the user. Commands such as `mise use` can also imply trust. For metadata inspection of unreviewed configuration, use `MISE_SAFE=1` with an appropriate command, for example `MISE_SAFE=1 mise ls`.
- Preserve existing exact pins unless the task calls for changing them. For a tool change, update the project pin and review the resulting `mise.lock` diff for versions, download origins, checksums, and target platforms. Keep unrelated upgrades out of the diff. Where a lockfile is in use, validate it with `mise lock --check` and use `mise install --locked` to reproduce the recorded toolchain.
- Inspect available tasks with `mise tasks ls` and the selected task with `mise tasks info <task>`. Run the relevant task with `mise run <task>`. After changing task definitions, use `mise tasks validate` where supported and run the affected task when its side effects are within scope.

[Coding agents](https://mise.jdx.dev/agents.html) · [Configuration trust and safe mode](https://mise.jdx.dev/security.html) · [Lockfile workflow](https://mise.jdx.dev/dev-tools/mise-lock.html) · [Tasks](https://mise.jdx.dev/tasks/)
