#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Defaults
readonly DEFAULT_SSH_KEY=$HOME/.ssh/id_ed25519

# Providers
readonly SUPPORTED_PROVIDERS=(gcp aws)

# Paths
readonly SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
readonly TERRAFORM_DIR=$INFRA_DIR/terraform

usage() {
  cat <<'EOF'
Usage: bootstrap.sh [--no-interactive] [--help]

Bootstraps every cloud provider the config uses and writes a single env.sh.
Providers are the config's default provider plus any vm.instances.<name>.provider override.
Runs setup-backend.sh first (Terraform state always lives in GCS), then gcp.sh and/or aws.sh.
Interactive by default. --no-interactive reads the environment without prompting.

DEPLOYMENT_CONFIG     Default: <config-dir>/deployment.json
BOOTSTRAP_CONFIG_DIR  Default: ~/.config/kyiv-air
BOOTSTRAP_OUTPUT_DIR  Required directory for credentials, backend config and env.sh
BOOTSTRAP_SSH_KEY     Default: ~/.ssh/id_ed25519 (private key; <path>.pub is registered with every provider)
BOOTSTRAP_ADMIN_IP    Public IP or CIDR allowed to SSH to the bastion (exported as TF_VAR_admin_ip). Default: detected via Google DNS (requires dig)

Each provider script also reads its own variables; see setup-backend.sh, gcp.sh and aws.sh --help.
EOF
}

read_admin_ip() {
  BOOTSTRAP_ADMIN_IP=${BOOTSTRAP_ADMIN_IP:-}
  if [[ -z "$BOOTSTRAP_ADMIN_IP" ]]; then
    BOOTSTRAP_ADMIN_IP=$(dig +short +time=5 +tries=1 TXT o-o.myaddr.l.google.com @ns1.google.com 2>/dev/null | tr -d '"' || true)
    [[ "$BOOTSTRAP_ADMIN_IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || BOOTSTRAP_ADMIN_IP=
  fi
  prompt_all BOOTSTRAP_ADMIN_IP
  [[ "$BOOTSTRAP_ADMIN_IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}(/[0-9]{1,2})?$ ]] \
    || die 'BOOTSTRAP_ADMIN_IP must be an IPv4 address or CIDR (e.g. 203.0.113.7).'
}

read_providers() {
  local provider
  jq -e '.provider | type == "string"' "$CONFIG_FILE" >/dev/null || die "$CONFIG_FILE has no default provider."
  mapfile -t providers < <(jq -r '[.provider] + [.vm.instances[]?.provider // empty] | unique | .[]' "$CONFIG_FILE")
  for provider in "${providers[@]}"; do
    [[ " ${SUPPORTED_PROVIDERS[*]} " == *" $provider "* ]] || die "Unsupported provider in $CONFIG_FILE: $provider"
  done
}

write_env_file() {
  local file=$1 provider inventories=()
  for provider in "${providers[@]}"; do inventories+=("$ANSIBLE_DIR/inventory.$provider.yml"); done
  {
    printf '#!/usr/bin/env bash\n\n'
    cat "$BOOTSTRAP_OUTPUT_DIR/backend.env"
    for provider in "${providers[@]}"; do cat "$BOOTSTRAP_OUTPUT_DIR/$provider.env"; done
    printf 'export TF_VAR_config_path=%q\n' "$CONFIG_FILE"
    printf 'export TF_VAR_admin_ip=%q\n' "$BOOTSTRAP_ADMIN_IP"
    printf 'export DEPLOYMENT_CONFIG=%q\n' "$CONFIG_FILE"
    printf 'export ANSIBLE_COLLECTIONS_PATH=%q\n' "$ANSIBLE_DIR"
    printf 'export ANSIBLE_INVENTORY=%q\n' "$(IFS=,; printf '%s' "${inventories[*]}")"
    printf 'export ANSIBLE_PRIVATE_KEY_FILE=%q\n' "$BOOTSTRAP_SSH_KEY"
    if (( ${#providers[@]} == 1 )); then
      printf 'export ANSIBLE_REMOTE_USER="$KYIV_AIR_%s_REMOTE_USER"\n' "${providers[0]^^}"
    fi
    printf 'export KYIV_AIR_SOURCE_DIR=%q\n\n' "$PROJECT_DIR"
    printf 'terraform -chdir=%q init %q\n' "$TERRAFORM_DIR" "-backend-config=$BOOTSTRAP_OUTPUT_DIR/gcp-backend.ini"
  } > "$file"
  chmod 0600 "$file"
}

parse_options "$@"
require_commands jq
read_paths
read_ssh_key "$DEFAULT_SSH_KEY"
read_admin_ip
require_vars DEPLOYMENT_CONFIG BOOTSTRAP_OUTPUT_DIR

prepare_dirs
require_ssh_key
read_providers
readonly ENV_FILE=$BOOTSTRAP_OUTPUT_DIR/env.sh
printf 'Providers to bootstrap: %s\n' "${providers[*]}"

# Running provider scripts with the shared settings resolved above
export BOOTSTRAP_WRAPPED=1 BOOTSTRAP_CONFIG_DIR DEPLOYMENT_CONFIG BOOTSTRAP_OUTPUT_DIR BOOTSTRAP_SSH_KEY
child_args=()
"$interactive" || child_args=(--no-interactive)
printf '\n== Backend ==\n'
"$SCRIPT_DIR/setup-backend.sh" "${child_args[@]}"
for provider in "${providers[@]}"; do
  printf '\n== %s ==\n' "$provider"
  "$SCRIPT_DIR/$provider.sh" "${child_args[@]}"
done

# Saving sourceable environment and initialization commands
write_env_file "$ENV_FILE"

printf '\nBootstrap complete. Source this file to set the environment and initialize Terraform:\n\n'
printf 'source %q\n' "$ENV_FILE"
