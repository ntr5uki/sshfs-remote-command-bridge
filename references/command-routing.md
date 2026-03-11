# Command Routing

## Decision Table

### Local mode

When `.sshfs-agent-mode` is missing or contains `local`:

- run all commands on the current machine
- do not call `SSH_SCRIPT`
- do not call `ssh` directly

Examples:

```bash
git status
uv run pytest
npm test
cargo test
```

### Remote mode

When `.sshfs-agent-mode` contains `remote`:

- run project execution commands through `SSH_SCRIPT`
- keep file editing and small local inspection in the current workspace
- do not bypass the wrapper

Standard pattern:

```bash
"$SSH_SCRIPT" -- "<original command>"
```

Examples:

```bash
"$SSH_SCRIPT" -- "git status"
"$SSH_SCRIPT" -- "git diff"
"$SSH_SCRIPT" -- "uv run pytest -q"
"$SSH_SCRIPT" -- "npm run dev"
"$SSH_SCRIPT" -- "cargo test"
```

If the wrapper does not auto-discover `.agent-remote.env`, pass the env file explicitly:

```bash
"$SSH_SCRIPT" --env-file .agent-remote.env -- "git status"
```

## Route These Commands

- test runners
- build commands
- application run commands
- project-scoped debug commands
- project-scoped `git` state/history commands
- shell commands whose output depends on the source-host environment, installed tools, services, or working tree

## Do Not Route These Actions

- editing files
- reading source files
- quick text search
- directory browsing
- static reasoning that does not need process execution

## Git Rules

In `remote` mode, prefer routing git commands that inspect repository state because the authoritative worktree may be on the source host.

Route by default:

- `git status`
- `git diff`
- `git log`
- `git show`
- `git branch`

Do not invent exceptions unless the user explicitly asks for the local mount's view.

## Failure Rules

If remote execution fails:

- surface the wrapper error
- do not automatically rerun locally
- do not switch modes implicitly

If configuration is invalid:

- report which file or key is wrong
- stop before command execution

## Notes For Wrapper Scripts

The wrapper script is responsible for transport details such as:

- ssh target selection
- remote working directory setup
- remote shell selection
- project env-file loading
- preset commands or argument quoting

The skill is responsible only for deciding whether the wrapper should be used.
