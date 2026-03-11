---
name: sshfs-remote-command-bridge
description: Use this skill when working in a project that may be opened through sshfs or mirrored from another machine, and the agent must decide whether project commands should run locally or be sent back to the source host through a wrapper script such as sshcmd.sh. This skill is for command routing, git status checks, test/build/debug execution, and project-mode detection via .sshfs-agent-mode and .agent-remote.env.
---

# SSHFS Remote Command Bridge

## Overview

Use this skill when file edits can happen directly in the current workspace, but project commands may need to run on the original machine instead of the current one.

This skill does not manage sshfs mounts. It tells the agent when to:

- run commands locally
- route commands through a configured wrapper script
- stop with a configuration error instead of guessing

Read [references/project-contract.md](references/project-contract.md) before using this skill in a project. Read [references/command-routing.md](references/command-routing.md) when you need the exact routing rules and failure handling.

The bundled wrapper script lives at `scripts/sshcmd.sh`.
Starter templates live at `.sshfs-agent-mode.example` and `.agent-remote.env.example`.

## Workflow

1. If the project is not configured yet, copy `.sshfs-agent-mode.example` to the project root as `.sshfs-agent-mode`.
2. If the project needs remote routing, copy `.agent-remote.env.example` to the project root as `.agent-remote.env` and fill in the real values.
3. Identify the project root.
4. Read `.sshfs-agent-mode` from the project root if it exists.
5. If the file is missing, treat the project as `local`.
6. If the file contains `local`, run project commands on the current machine.
7. If the file contains `remote`, load `.agent-remote.env` from the project root and validate the required keys.
8. In `remote` mode, send project commands through `SSH_SCRIPT`. Do not call `ssh` directly.
9. If mode or config is invalid, stop and report the exact issue.

## Mode Detection

The project root may contain `.sshfs-agent-mode`.

Valid values:

- `local`
- `remote`

Rules:

- Missing file means `local`
- Any other value is an error
- Do not infer mode from hostnames, mount paths, pwd output, or git remotes when the file is absent

## What To Route

In `remote` mode, route project execution commands through `SSH_SCRIPT`, including:

- test commands
- build commands
- run/debug commands
- project-scoped `git` commands such as `git status`, `git diff`, `git log`, `git show`
- other project-scoped shell commands whose result depends on the source machine environment

Do not route:

- file reads
- code edits
- small searches
- directory listing used only for navigation

If a command mixes navigation with execution, route the whole command through `SSH_SCRIPT`.

## Remote Command Contract

The project root must contain `.agent-remote.env` in `remote` mode.

Required keys:

- `SSH_SCRIPT`
- `SSH_HOST`
- `SSH_DIR`
- `SSH_MODE`

Use `SSH_SCRIPT` as the only execution entrypoint. The standard invocation is:

```bash
"$SSH_SCRIPT" -- "<original command>"
```

The bundled `scripts/sshcmd.sh` is env-aware:

- it accepts `--env-file <path>`
- it honors `SSH_ENV_FILE`
- it auto-discovers `.agent-remote.env` from the current directory upward

If the project already points `SSH_SCRIPT` at the bundled script, the agent usually does not need to pass host, dir, or mode manually.

Recommended setup flow:

```bash
cp /path/to/installed/sshfs-remote-command-bridge/.sshfs-agent-mode.example .sshfs-agent-mode
cp /path/to/installed/sshfs-remote-command-bridge/.agent-remote.env.example .agent-remote.env
```

Then edit `.agent-remote.env` in the project root and replace the placeholder values.

Do not bypass the wrapper by calling `ssh "$SSH_HOST" ...` directly, even if the host is known.

## Failure Handling

Stop and report the problem if:

- `.sshfs-agent-mode` contains an invalid value
- `.agent-remote.env` is missing in `remote` mode
- any required key is missing
- `SSH_SCRIPT` fails

Do not silently retry locally after a remote-wrapper failure. Do not fabricate defaults.

## Examples

Typical trigger requests:

- "Run the tests for this sshfs-mounted project."
- "Check git status, but this workspace mirrors another machine."
- "Debug the app on the source host, not on the mounted machine."
- "Figure out whether commands should stay local or go through sshcmd.sh."

Typical local-mode behavior:

```bash
git status
uv run pytest
```

Typical remote-mode behavior:

```bash
"$SSH_SCRIPT" -- "git status"
"$SSH_SCRIPT" -- "uv run pytest"
```
