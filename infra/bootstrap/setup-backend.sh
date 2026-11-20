#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
export CLOUDSDK_CORE_DISABLE_PROMPTS=1

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Defaults
readonly DEFAULT_STATE_PREFIX=terraform/state

# Terraform service account
readonly SERVICE_ACCOUNT_NAME=terraform
readonly SERVICES=(
  cloudresourcemanager.googleapis.com
  cloudbilling.googleapis.com
  serviceusage.googleapis.com
  iam.googleapis.com
  storage.googleapis.com
)
IAM_RETRY_PATTERN='does not exist|not found|NOT_FOUND|concurrent policy|Please retry'

usage() {
  cat <<'EOF'
Usage: setup-backend.sh [--no-interactive] [--help]

Sets up the Terraform state backend in Google Cloud, used for every provider.
Interactive by default. --no-interactive reads the environment without prompting.
Bucket location comes from the config: mappings.gcp.regions[region].

BOOTSTRAP_PROJECT_ID       Google Cloud project for the state (and GCP workloads). Default: gcp.project_id from the config
BOOTSTRAP_BILLING_ACCOUNT  Required billing account ID
BOOTSTRAP_BUCKET           Default: <project-id>-tfstate
BOOTSTRAP_STATE_PREFIX     Default: terraform/state
DEPLOYMENT_CONFIG          Default: <config-dir>/deployment.json
BOOTSTRAP_CONFIG_DIR       Default: ~/.config/kyiv-air
EOF
}

backend_value() {
  awk -F ' = ' -v key="$2" '$1 == key { gsub(/"/, "", $2); print $2 }' "$1"
}

check_backend_file() {
  local file=$1
  shift
  [[ -e "$file" ]] || return 0
  while (( $# )); do
    [[ "$(backend_value "$file" "$1")" == "$2" ]] || die "Existing $file conflicts with selected settings."
    shift 2
  done
  chmod 0600 "$file"
}

write_backend_file() {
  local file=$1
  shift
  [[ ! -f "$file" ]] || return 0
  while (( $# )); do
    printf '%s = "%s"\n' "$1" "$2"
    shift 2
  done > "$file"
  chmod 0600 "$file"
}

parse_options "$@"
require_commands gcloud jq awk
read_paths

# Reading project ID & billing account
BOOTSTRAP_PROJECT_ID=${BOOTSTRAP_PROJECT_ID:-$(config_value .gcp.project_id)}
BOOTSTRAP_BILLING_ACCOUNT=${BOOTSTRAP_BILLING_ACCOUNT:-}
prompt_all BOOTSTRAP_PROJECT_ID BOOTSTRAP_BILLING_ACCOUNT
require_vars BOOTSTRAP_PROJECT_ID BOOTSTRAP_BILLING_ACCOUNT DEPLOYMENT_CONFIG BOOTSTRAP_OUTPUT_DIR

# Reading parameters with defaults
BOOTSTRAP_BUCKET=${BOOTSTRAP_BUCKET:-$BOOTSTRAP_PROJECT_ID-tfstate}
BOOTSTRAP_STATE_PREFIX=${BOOTSTRAP_STATE_PREFIX:-$DEFAULT_STATE_PREFIX}
prompt_all BOOTSTRAP_BUCKET BOOTSTRAP_STATE_PREFIX

prepare_dirs
REGION=$(config_mapping gcp regions region)
readonly REGION
readonly BACKEND_FILE=$BOOTSTRAP_OUTPUT_DIR/gcp-backend.ini
readonly KEY_FILE=$BOOTSTRAP_OUTPUT_DIR/gcp-terraform-key.json
readonly ENV_FILE=$BOOTSTRAP_OUTPUT_DIR/backend.env
readonly ACCOUNT=$SERVICE_ACCOUNT_NAME@$BOOTSTRAP_PROJECT_ID.iam.gserviceaccount.com

check_backend_file "$BACKEND_FILE" bucket "$BOOTSTRAP_BUCKET" prefix "$BOOTSTRAP_STATE_PREFIX"

# Validating existing key
if [[ -e "$KEY_FILE" ]]; then
  jq -e --arg project "$BOOTSTRAP_PROJECT_ID" --arg email "$ACCOUNT" '
    .type == "service_account" and .project_id == $project and .client_email == $email
    and (.private_key_id | type == "string" and length > 0)
    and (.private_key | type == "string" and length > 0)
  ' "$KEY_FILE" >/dev/null || die "Invalid or mismatched local key: $KEY_FILE. Recover the correct credential before rerunning."
  chmod 0600 "$KEY_FILE"
fi

# Checking user auth
caller=$(gcloud auth list --filter=status:ACTIVE --format='value(account)')
[[ -n "$caller" ]] || die 'Authenticate first with gcloud auth login.'

# Creating project
projects=$(gcloud projects list --filter="projectId=$BOOTSTRAP_PROJECT_ID" --format=json)
if ! jq -e --arg project "$BOOTSTRAP_PROJECT_ID" 'any(.[]; .projectId == $project)' <<< "$projects" >/dev/null; then
  gcloud projects create "$BOOTSTRAP_PROJECT_ID" --name="$BOOTSTRAP_PROJECT_ID" --quiet
fi
# Validating project
project=$(gcloud projects describe "$BOOTSTRAP_PROJECT_ID" --format=json)
jq -e '.lifecycleState == "ACTIVE"' <<< "$project" >/dev/null || die 'Project is not active.'

# Validating billing account link to project
billing=$(gcloud billing projects describe "$BOOTSTRAP_PROJECT_ID" --format=json)
linked_account=$(jq -r '.billingAccountName // ""' <<< "$billing")
if [[ -z "$linked_account" ]]; then
  gcloud billing projects link "$BOOTSTRAP_PROJECT_ID" --billing-account="$BOOTSTRAP_BILLING_ACCOUNT" --quiet
elif [[ "$linked_account" != "billingAccounts/$BOOTSTRAP_BILLING_ACCOUNT" ]]; then
  die 'Project is linked to a different billing account; refusing to change it.'
fi
billing=$(gcloud billing projects describe "$BOOTSTRAP_PROJECT_ID" --format=json)
jq -e '.billingEnabled == true' <<< "$billing" >/dev/null || die 'Billing is not enabled. Check the linked billing account.'

# Enabling services
gcloud services enable "${SERVICES[@]}" --project="$BOOTSTRAP_PROJECT_ID" --quiet

# Creating service account
accounts=$(gcloud iam service-accounts list --project="$BOOTSTRAP_PROJECT_ID" --format=json)
if ! jq -e --arg email "$ACCOUNT" 'any(.[]; .email == $email)' <<< "$accounts" >/dev/null; then
  gcloud iam service-accounts create "$SERVICE_ACCOUNT_NAME" --display-name='Terraform deployment' --project="$BOOTSTRAP_PROJECT_ID" --quiet
fi
retry_iam gcloud iam service-accounts describe "$ACCOUNT" --project="$BOOTSTRAP_PROJECT_ID" --format=json

# Validating service account key
keys=$(gcloud iam service-accounts keys list --iam-account="$ACCOUNT" --managed-by=user --project="$BOOTSTRAP_PROJECT_ID" --format=json)
if [[ -f "$KEY_FILE" ]]; then
  key_id=$(jq -er '.private_key_id' "$KEY_FILE")
  jq -e --arg id "$key_id" 'any(.[]; (.name | endswith("/" + $id)) and (.disabled != true))' <<< "$keys" >/dev/null \
    || die 'The local key is absent or disabled. Recover credentials before rerunning.'
elif [[ $(jq 'length' <<< "$keys") -gt 0 ]]; then
  die "Remote service-account keys exist, but $KEY_FILE is missing. Restore a matching key or explicitly revoke lost keys before rerunning."
fi

# Creating service account key
if [[ ! -f "$KEY_FILE" ]]; then
  gcloud iam service-accounts keys create "$KEY_FILE" --iam-account="$ACCOUNT" --project="$BOOTSTRAP_PROJECT_ID" --quiet \
    || die "Key creation failed. Check service-account key policy and recover any partially created key before rerunning."
  chmod 0600 "$KEY_FILE"
fi

# Creating bucket
buckets=$(gcloud storage buckets list --project="$BOOTSTRAP_PROJECT_ID" --format='value(name)')
bucket_exists=false
while read -r name; do
  if [[ "$name" == "$BOOTSTRAP_BUCKET" || "$name" == "gs://$BOOTSTRAP_BUCKET" || "$name" == "gs://$BOOTSTRAP_BUCKET/" ]]; then
    bucket_exists=true
  fi
done <<< "$buckets"
if ! "$bucket_exists"; then
  gcloud storage buckets create "gs://$BOOTSTRAP_BUCKET" --project="$BOOTSTRAP_PROJECT_ID" \
    --location="$REGION" --uniform-bucket-level-access --public-access-prevention --quiet
fi

# Validating bucket
retry_iam gcloud storage buckets describe "gs://$BOOTSTRAP_BUCKET" --raw --project="$BOOTSTRAP_PROJECT_ID" --format=json
bucket=$RETRY_OUTPUT
project_number=$(jq -er '.projectNumber | tostring' <<< "$project")
jq -e --arg project "$project_number" --arg region "$REGION" '
  (.projectNumber | tostring) == $project and (.location | ascii_downcase) == $region
' <<< "$bucket" >/dev/null || die 'State bucket belongs to a different project or location.'

# Updating bucket config
retry_iam gcloud storage buckets update "gs://$BOOTSTRAP_BUCKET" --project="$BOOTSTRAP_PROJECT_ID" \
  --uniform-bucket-level-access --public-access-prevention --quiet

# Adding storage role to service account
retry_iam gcloud storage buckets add-iam-policy-binding "gs://$BOOTSTRAP_BUCKET" \
  --project="$BOOTSTRAP_PROJECT_ID" --member="serviceAccount:$ACCOUNT" --role=roles/storage.objectAdmin --quiet

# Saving new config
update_config --arg project "$BOOTSTRAP_PROJECT_ID" '.gcp.project_id = $project'
write_backend_file "$BACKEND_FILE" bucket "$BOOTSTRAP_BUCKET" prefix "$BOOTSTRAP_STATE_PREFIX"
write_env_fragment "$ENV_FILE" "GOOGLE_APPLICATION_CREDENTIALS=$KEY_FILE"

printf 'Backend ready: gs://%s/%s\n' "$BOOTSTRAP_BUCKET" "$BOOTSTRAP_STATE_PREFIX"
