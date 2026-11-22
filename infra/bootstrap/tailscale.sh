#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
export CLOUDSDK_CORE_DISABLE_PROMPTS=1

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Tailscale API
readonly API_URL=https://api.tailscale.com/api/v2
readonly REQUIRED_SCOPES=(auth_keys policy_file)
readonly KEY_EXPIRY_SECONDS=7776000

usage() {
  cat <<'EOF'
Usage: tailscale.sh [--no-interactive] [--help]

Checks the Tailscale OAuth client and stores a single-use auth key for the bastion in the secret
manager of every cloud the config uses (tailscale.auth_key_secret). A stored key that is still valid
is kept; a used, expired or revoked one is replaced. Rerun before recreating a bastion.
The OAuth credentials are read from the environment only and are not saved.

Terraform owns the whole tailnet policy file. One manual step comes first, because an OAuth client
can only be given a tag that already exists in the policy:
  1. In the admin console (Access controls), add  "tagOwners": {"tag:<router_tag>": ["autogroup:admin"]}
     using tailscale.router_tag from the config.
  2. Create an OAuth client (Settings > OAuth clients) with write access to Auth Keys and Policy File,
     and give it that tag.

TAILSCALE_OAUTH_CLIENT_ID      Required OAuth client ID
TAILSCALE_OAUTH_CLIENT_SECRET  Required OAuth client secret
BOOTSTRAP_AWS_PROFILE          AWS CLI profile you sign in with, when the config uses AWS. Default: $AWS_PROFILE or default
DEPLOYMENT_CONFIG              Default: <config-dir>/deployment.json
BOOTSTRAP_CONFIG_DIR           Default: ~/.config/kyiv-air
EOF
}

tailscale_api() {
  local method=$1 path=$2
  shift 2
  printf 'Authorization: Bearer %s\n' "$access_token" \
    | curl -fsS -X "$method" -H @- -H 'Content-Type: application/json' "$@" "$API_URL$path"
}

key_is_valid() {
  local key_id
  key_id=$(cut -d- -f3 <<< "$1")
  [[ -n "$key_id" ]] || return 1
  tailscale_api GET "/tailnet/-/keys/$key_id" 2>/dev/null | jq -e '.invalid != true and .revoked == null' >/dev/null
}

create_key() {
  local request
  request=$(jq -cn --arg tag "tag:$router_tag" --argjson expiry "$KEY_EXPIRY_SECONDS" '{
    capabilities: { devices: { create: { reusable: false, ephemeral: false, preauthorized: true, tags: [$tag] } } },
    expirySeconds: $expiry
  }')
  tailscale_api POST /tailnet/-/keys --data "$request" | jq -er '.key'
}

store_gcp_key() {
  local project current key
  project=$(config_value .gcp.project_id)
  [[ -n "$project" ]] || die "$CONFIG_FILE has no gcp.project_id. Run setup-backend.sh first."
  if ! gcloud secrets describe "$secret_name" --project="$project" >/dev/null 2>&1; then
    gcloud secrets create "$secret_name" --project="$project" --replication-policy=automatic \
      --labels="project=$name_prefix" --quiet >/dev/null
  fi
  current=$(gcloud secrets versions access latest --secret="$secret_name" --project="$project" 2>/dev/null || true)
  if [[ -n "$current" ]] && key_is_valid "$current"; then
    printf 'gcp: kept the valid auth key in %s\n' "$secret_name"
    return
  fi
  key=$(create_key) || die 'Could not create a Tailscale auth key. Check that the OAuth client has the router tag.'
  printf '%s' "$key" | gcloud secrets versions add "$secret_name" --project="$project" --data-file=- --quiet >/dev/null
  printf 'gcp: stored a new auth key in %s\n' "$secret_name"
}

store_aws_key() {
  local aws current key
  BOOTSTRAP_AWS_PROFILE=${BOOTSTRAP_AWS_PROFILE:-${AWS_PROFILE:-default}}
  prompt_all BOOTSTRAP_AWS_PROFILE
  aws=(aws --profile "$BOOTSTRAP_AWS_PROFILE" --region "$(config_mapping aws regions region)")
  if ! "${aws[@]}" secretsmanager describe-secret --secret-id "$secret_name" >/dev/null 2>&1; then
    "${aws[@]}" secretsmanager create-secret --name "$secret_name" --tags "Key=project,Value=$name_prefix" >/dev/null
  fi
  current=$("${aws[@]}" secretsmanager get-secret-value --secret-id "$secret_name" --query SecretString --output text 2>/dev/null || true)
  if [[ -n "$current" ]] && key_is_valid "$current"; then
    printf 'aws: kept the valid auth key in %s\n' "$secret_name"
    return
  fi
  key=$(create_key) || die 'Could not create a Tailscale auth key. Check that the OAuth client has the router tag.'
  printf '%s' "$key" | "${aws[@]}" secretsmanager put-secret-value --secret-id "$secret_name" --secret-string file:///dev/stdin >/dev/null
  printf 'aws: stored a new auth key in %s\n' "$secret_name"
}

parse_options "$@"
require_commands curl jq cut
read_paths

# Reading OAuth client
[[ -n "${TAILSCALE_OAUTH_CLIENT_ID:-}" && -n "${TAILSCALE_OAUTH_CLIENT_SECRET:-}" ]] \
  || die 'Export TAILSCALE_OAUTH_CLIENT_ID and TAILSCALE_OAUTH_CLIENT_SECRET first.'
require_vars DEPLOYMENT_CONFIG BOOTSTRAP_OUTPUT_DIR

prepare_dirs
router_tag=$(config_value .tailscale.router_tag)
name_prefix=$(config_value .name_prefix)
secret_name=$(config_value .tailscale.auth_key_secret)
[[ -n "$router_tag" && -n "$secret_name" && -n "$name_prefix" ]] || die "$CONFIG_FILE needs name_prefix, tailscale.router_tag and tailscale.auth_key_secret."
mapfile -t providers < <(jq -r '[.provider] + [.vm.instances[]?.provider // empty] | unique | .[]' "$CONFIG_FILE")

# Checking the OAuth client
token=$(printf 'client_id=%s&client_secret=%s' "$TAILSCALE_OAUTH_CLIENT_ID" "$TAILSCALE_OAUTH_CLIENT_SECRET" \
  | curl -fsS --data @- "$API_URL/oauth/token") \
  || die "Tailscale rejected the OAuth client. Check TAILSCALE_OAUTH_CLIENT_ID and TAILSCALE_OAUTH_CLIENT_SECRET."
for scope in "${REQUIRED_SCOPES[@]}"; do
  jq -e --arg scope "$scope" '(.scope // $scope) | split(" ") | any(. == $scope or . == "all")' <<< "$token" >/dev/null \
    || die "The OAuth client lacks the $scope scope. Recreate it with Auth Keys and Policy File write access and tag:$router_tag."
done
access_token=$(jq -er '.access_token' <<< "$token")

# Storing the bastions' auth keys
for provider in "${providers[@]}"; do
  case "$provider" in
    gcp) require_commands gcloud; store_gcp_key ;;
    aws) require_commands aws; store_aws_key ;;
    *) printf '%s: skipped, no bastion support for this provider yet\n' "$provider" ;;
  esac
done

printf 'Tailscale ready. Terraform will replace the whole tailnet policy on the next apply.\n'
