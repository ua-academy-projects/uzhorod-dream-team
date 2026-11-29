#!/usr/bin/env bash

readonly IAM_ATTEMPTS=6
readonly IAM_RETRY_SECONDS=2
readonly MAX_RETRY_SECONDS=16
readonly INFRA_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
readonly ANSIBLE_DIR=$INFRA_DIR/ansible
readonly PROJECT_DIR=$(cd "$INFRA_DIR/.." && pwd)

interactive=true
IAM_RETRY_PATTERN=${IAM_RETRY_PATTERN:-}
RETRY_OUTPUT=

die() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

prompt() {
  local name=$1 answer
  read -r -p "$name [${!name:-}]: " answer || die "Input ended. Use --no-interactive for unattended runs."
  [[ -z "$answer" ]] || printf -v "$name" '%s' "$answer"
}

prompt_all() {
  "$interactive" || return 0
  local name
  for name in "$@"; do prompt "$name"; done
}

prompt_shared() {
  [[ -z "${BOOTSTRAP_WRAPPED:-}" ]] || return 0
  prompt_all "$@"
}

retry_iam() {
  local attempt delay=$IAM_RETRY_SECONDS output
  for (( attempt=1; attempt<=IAM_ATTEMPTS; attempt++ )); do
    if output=$("$@" 2>&1); then RETRY_OUTPUT=$output; return 0; fi
    if [[ -z "$IAM_RETRY_PATTERN" || ! "$output" =~ $IAM_RETRY_PATTERN ]]; then
      printf '%s\n' "$output" >&2
      return 1
    fi
    if (( attempt == IAM_ATTEMPTS )); then
      printf '%s\n' "$output" >&2
      return 1
    fi
    printf 'Waiting for IAM propagation (%s/%s)...\n' "$attempt" "$IAM_ATTEMPTS" >&2
    sleep "$delay"
    delay=$((delay * 2))
    (( delay <= MAX_RETRY_SECONDS )) || delay=$MAX_RETRY_SECONDS
  done
}

parse_options() {
  local argument
  for argument in "$@"; do
    case "$argument" in
      --help|-h) usage; exit 0 ;;
      --no-interactive) interactive=false ;;
      *) usage >&2; die "Unknown argument: $argument" ;;
    esac
  done
}

require_commands() {
  local dependency
  for dependency in "$@"; do
    command -v "$dependency" >/dev/null || die "Install $dependency before running bootstrap."
  done
}

require_vars() {
  local name missing=()
  for name in "$@"; do
    [[ -n "${!name:-}" ]] || missing+=("$name")
  done
  if (( ${#missing[@]} )); then
    printf 'Missing required environment variable: %s\n' "${missing[@]}" >&2
    exit 1
  fi
}

read_paths() {
  BOOTSTRAP_CONFIG_DIR=${BOOTSTRAP_CONFIG_DIR:-$HOME/.config/kyiv-air}
  prompt_shared BOOTSTRAP_CONFIG_DIR
  BOOTSTRAP_CONFIG_DIR=${BOOTSTRAP_CONFIG_DIR/#\~/$HOME}
  DEPLOYMENT_CONFIG=${DEPLOYMENT_CONFIG:-$BOOTSTRAP_CONFIG_DIR/deployment.json}
  prompt_shared DEPLOYMENT_CONFIG
  DEPLOYMENT_CONFIG=${DEPLOYMENT_CONFIG/#\~/$HOME}
  BOOTSTRAP_OUTPUT_DIR=${BOOTSTRAP_OUTPUT_DIR:-}
  prompt_shared BOOTSTRAP_OUTPUT_DIR
  BOOTSTRAP_OUTPUT_DIR=${BOOTSTRAP_OUTPUT_DIR/#\~/$HOME}
}

read_ssh_key() {
  BOOTSTRAP_SSH_KEY=${BOOTSTRAP_SSH_KEY:-$1}
  prompt_shared BOOTSTRAP_SSH_KEY
  BOOTSTRAP_SSH_KEY=${BOOTSTRAP_SSH_KEY/#\~/$HOME}
}

prepare_dirs() {
  install -d -m 0700 "$BOOTSTRAP_CONFIG_DIR"
  install -d -m 0700 "$BOOTSTRAP_OUTPUT_DIR"
  BOOTSTRAP_CONFIG_DIR=$(cd "$BOOTSTRAP_CONFIG_DIR" && pwd)
  BOOTSTRAP_OUTPUT_DIR=$(cd "$BOOTSTRAP_OUTPUT_DIR" && pwd)
  CONFIG_FILE=$(realpath "$DEPLOYMENT_CONFIG")
  jq -e 'type == "object"' "$CONFIG_FILE" >/dev/null || die "Expected a JSON object in $CONFIG_FILE."
}

require_ssh_key() {
  [[ -f "$BOOTSTRAP_SSH_KEY" && -f "$BOOTSTRAP_SSH_KEY.pub" ]] \
    || die "SSH key pair not found at $BOOTSTRAP_SSH_KEY(.pub). Create one with ssh-keygen -t ed25519 or set BOOTSTRAP_SSH_KEY."
}

config_region() {
  [[ -f "$DEPLOYMENT_CONFIG" ]] || die "Config file not found: $DEPLOYMENT_CONFIG"
  jq -er --arg provider "$1" '.mappings[$provider].regions[.region].name // empty' "$DEPLOYMENT_CONFIG" 2>/dev/null \
    || die "$DEPLOYMENT_CONFIG has no mappings.$1.regions entry for its region."
}

config_zone() {
  [[ -f "$DEPLOYMENT_CONFIG" ]] || die "Config file not found: $DEPLOYMENT_CONFIG"
  jq -er --arg provider "$1" '.mappings[$provider].regions[.region].zones[.zone] // empty' "$DEPLOYMENT_CONFIG" 2>/dev/null \
    || die "$DEPLOYMENT_CONFIG has no mappings.$1.regions.<region>.zones entry for its zone."
}

config_value() {
  jq -r "$1 // empty" "$DEPLOYMENT_CONFIG" 2>/dev/null || true
}

config_providers() {
  jq -r '[.provider] + (if .modes.managed_sql then [.managed_sql.provider // .provider] else [] end) + [.vm.instances[]?.provider // empty] | unique | .[]' "$CONFIG_FILE"
}

update_config() {
  local config_temp
  config_temp=$(mktemp "${CONFIG_FILE}.XXXXXX")
  jq "$@" "$CONFIG_FILE" > "$config_temp"
  chmod --reference="$CONFIG_FILE" "$config_temp"
  mv "$config_temp" "$CONFIG_FILE"
}

write_env_fragment() {
  local file=$1 pair
  shift
  for pair in "$@"; do
    printf 'export %s=%q\n' "${pair%%=*}" "${pair#*=}"
  done > "$file"
  chmod 0600 "$file"
}
