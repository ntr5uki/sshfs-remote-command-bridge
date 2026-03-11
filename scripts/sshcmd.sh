#!/usr/bin/env bash
set -euo pipefail

# Helper to send project commands to a source host over SSH.
# Designed to work well with a project-level .agent-remote.env file.

DEFAULT_ENV_BASENAME=".agent-remote.env"

trim() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "$value"
}

unquote() {
  local value="$1"
  if [[ ${#value} -ge 2 ]]; then
    if [[ "${value:0:1}" == '"' && "${value: -1}" == '"' ]]; then
      printf '%s' "${value:1:${#value}-2}"
      return
    fi
    if [[ "${value:0:1}" == "'" && "${value: -1}" == "'" ]]; then
      printf '%s' "${value:1:${#value}-2}"
      return
    fi
  fi
  printf '%s' "$value"
}

find_upward_file() {
  local start_dir="$1"
  local target_name="$2"
  local dir="$start_dir"

  while true; do
    if [[ -f "$dir/$target_name" ]]; then
      printf '%s\n' "$dir/$target_name"
      return 0
    fi
    if [[ "$dir" == "/" ]]; then
      return 1
    fi
    dir="$(dirname "$dir")"
  done
}

load_env_file() {
  local path="$1"
  local line key raw_value value

  while IFS= read -r line || [[ -n "$line" ]]; do
    line="$(trim "$line")"
    [[ -z "$line" || "${line:0:1}" == "#" ]] && continue
    [[ "$line" != *=* ]] && continue

    key="$(trim "${line%%=*}")"
    raw_value="$(trim "${line#*=}")"
    value="$(unquote "$raw_value")"

    case "$key" in
      SSH_SCRIPT|SSH_HOST|SSH_DIR|SSH_MODE)
        printf -v "$key" '%s' "$value"
        ;;
    esac
  done < "$path"
}

print_help() {
  cat <<'USAGE'
Usage:
  ./sshcmd.sh [options] -- <command...>
  ./sshcmd.sh [options] <command...>
  ./sshcmd.sh [options] --test|--run|--status|--ls

Options:
  -H, --host <alias>       SSH host alias from ~/.ssh/config
  -D, --dir <path>         Remote project path
  -m, --mode <cmd|bash>    Remote shell mode
  -e, --env-file <path>    Explicit .agent-remote.env file
      --print-config       Print resolved config and exit
      --no-cd              Do not prepend "cd" to remote command
      --dry-run            Print final SSH command without executing
  -h, --help               Show this help

Env file discovery:
  1. --env-file
  2. SSH_ENV_FILE
  3. .agent-remote.env in the current directory or any parent directory

Precedence:
  CLI flags override env file values.

Presets:
      --ls                 Run "dir" (cmd) or "ls -la" (bash)
      --status             Run "git status"
      --test               Run unittest discovery
      --run                Run application entry (python main.py)

Examples:
  ./sshcmd.sh --status
  ./sshcmd.sh --env-file .agent-remote.env -- "uv run pytest -q"
  ./sshcmd.sh -H v850s -D "D:\\CODE\\...\\project" -- "uv run python main.py"
USAGE
}

env_file="${SSH_ENV_FILE:-}"
host=""
remote_dir=""
mode=""
use_cd=1
dry_run=0
print_config=0
preset=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -H|--host)
      host="${2:-}"
      shift 2
      ;;
    -D|--dir)
      remote_dir="${2:-}"
      shift 2
      ;;
    -m|--mode)
      mode="${2:-}"
      shift 2
      ;;
    -e|--env-file)
      env_file="${2:-}"
      shift 2
      ;;
    --print-config)
      print_config=1
      shift
      ;;
    --no-cd)
      use_cd=0
      shift
      ;;
    --dry-run)
      dry_run=1
      shift
      ;;
    --ls)
      preset="ls"
      shift
      ;;
    --status)
      preset="status"
      shift
      ;;
    --test)
      preset="test"
      shift
      ;;
    --run)
      preset="run"
      shift
      ;;
    -h|--help)
      print_help
      exit 0
      ;;
    --)
      shift
      break
      ;;
    -*)
      echo "Unknown option: $1" >&2
      print_help >&2
      exit 2
      ;;
    *)
      break
      ;;
  esac
done

if [[ -z "$env_file" ]]; then
  if discovered_env="$(find_upward_file "$PWD" "$DEFAULT_ENV_BASENAME")"; then
    env_file="$discovered_env"
  fi
fi

if [[ -n "$env_file" ]]; then
  if [[ ! -f "$env_file" ]]; then
    echo "Env file not found: $env_file" >&2
    exit 2
  fi
  load_env_file "$env_file"
fi

host="${host:-${SSH_HOST:-}}"
remote_dir="${remote_dir:-${SSH_DIR:-}}"
mode="${mode:-${SSH_MODE:-cmd}}"

if [[ -z "$host" ]]; then
  echo "Missing SSH host. Set SSH_HOST in .agent-remote.env or pass --host." >&2
  exit 2
fi

if [[ -z "$remote_dir" && $use_cd -eq 1 ]]; then
  echo "Missing SSH dir. Set SSH_DIR in .agent-remote.env or pass --dir." >&2
  exit 2
fi

if [[ "$mode" != "cmd" && "$mode" != "bash" ]]; then
  echo "Unsupported mode: $mode (expected: cmd|bash)" >&2
  exit 2
fi

if [[ -n "$preset" && $# -gt 0 ]]; then
  echo "Preset options cannot be combined with custom command arguments." >&2
  exit 2
fi

if [[ -n "$preset" ]]; then
  case "$preset" in
    ls)
      if [[ "$mode" == "cmd" ]]; then
        user_cmd='dir'
      else
        user_cmd='ls -la'
      fi
      ;;
    status)
      user_cmd='git status'
      ;;
    test)
      user_cmd='uv run python -m unittest discover -s tests -v'
      ;;
    run)
      user_cmd='uv run python main.py'
      ;;
    *)
      echo "Unsupported preset: $preset" >&2
      exit 2
      ;;
  esac
else
  if [[ $# -eq 0 ]]; then
    echo "No command provided." >&2
    print_help >&2
    exit 2
  fi
  user_cmd="$*"
fi

if [[ "$mode" == "cmd" ]]; then
  if [[ $use_cd -eq 1 ]]; then
    remote_cmd="cd /d \"$remote_dir\" && $user_cmd"
  else
    remote_cmd="$user_cmd"
  fi
else
  if [[ $use_cd -eq 1 ]]; then
    remote_cmd="cd \"$remote_dir\" && $user_cmd"
  else
    remote_cmd="$user_cmd"
  fi
fi

if [[ $print_config -eq 1 ]]; then
  cat <<EOF
ENV_FILE=${env_file:-}
SSH_HOST=$host
SSH_DIR=$remote_dir
SSH_MODE=$mode
USE_CD=$use_cd
EOF
  exit 0
fi

if [[ $dry_run -eq 1 ]]; then
  printf 'ssh %q %q\n' "$host" "$remote_cmd"
  exit 0
fi

exec ssh "$host" "$remote_cmd"
