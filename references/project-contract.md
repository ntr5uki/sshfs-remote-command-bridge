# Project Contract

This skill expects a project to expose two files at its root.

The skill bundles starter templates:

- `.sshfs-agent-mode.example`
- `.agent-remote.env.example`

Copy those templates into the project root and remove the `.example` suffix before use.

## 1. `.sshfs-agent-mode`

This file controls whether project commands run locally or on the source host.

Allowed values:

```text
local
remote
```

Rules:

- missing file: treat as `local`
- `local`: all commands run on the current machine
- `remote`: project commands must be sent through the configured wrapper script
- any other value: hard error

Example:

```text
remote
```

Bundled template:

```text
.sshfs-agent-mode.example
```

## 2. `.agent-remote.env`

This file is required when `.sshfs-agent-mode` is `remote`.

Format: shell-style `KEY=value` lines.

Required keys:

```bash
SSH_SCRIPT=/absolute/path/to/sshcmd.sh
SSH_HOST=v850s
SSH_DIR=D:\CODE\PY_PROJECT\PY_IOL\py_modules\PY_h5-data-ui
SSH_MODE=cmd
```

Bundled template:

```text
.agent-remote.env.example
```

Key semantics:

- `SSH_SCRIPT`: wrapper script used for all remote command execution
- `SSH_HOST`: source-host alias or host identifier consumed by the wrapper
- `SSH_DIR`: source-machine project directory consumed by the wrapper
- `SSH_MODE`: shell mode consumed by the wrapper, typically `cmd` or `bash`

## Loading Rules

When in `remote` mode:

1. Read `.agent-remote.env`
2. Validate all required keys exist and are non-empty
3. Use `SSH_SCRIPT` as the only command entrypoint

Suggested setup sequence:

```bash
cp /path/to/installed/sshfs-remote-command-bridge/.sshfs-agent-mode.example .sshfs-agent-mode
cp /path/to/installed/sshfs-remote-command-bridge/.agent-remote.env.example .agent-remote.env
```

Then edit `.agent-remote.env` and replace placeholder values.

Recommended layout when using this skill's bundled script:

```bash
SSH_SCRIPT=/path/to/sshfs-remote-command-bridge/scripts/sshcmd.sh
SSH_HOST=v850s
SSH_DIR=D:\CODE\PY_PROJECT\PY_IOL\py_modules\PY_h5-data-ui
SSH_MODE=cmd
```

The bundled script can auto-discover `.agent-remote.env`, so an agent can usually run:

```bash
"$SSH_SCRIPT" -- "git status"
```

without manually re-passing host, dir, or mode.

Do not:

- infer values from the current mount path
- read host settings from unrelated dotfiles
- replace missing keys with guessed defaults

## Existing Wrapper Compatibility

An existing wrapper such as `sshcmd.sh` may internally support env-file loading, defaults, flags, or presets.

That does not change the skill contract:

- the skill still treats `.agent-remote.env` as the project fact source
- the agent still routes commands through `SSH_SCRIPT`
- if the project declares `remote` mode but omits the config, the correct behavior is to stop and report the missing config
