#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
export CLOUDSDK_CORE_DISABLE_PROMPTS=1

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Defaults
readonly DEFAULT_SSH_KEY=$HOME/.ssh/google_compute_engine

# Terraform service account
readonly SERVICE_ACCOUNT_NAME=terraform
readonly SERVICES=(
  compute.googleapis.com
  oslogin.googleapis.com
  secretmanager.googleapis.com
  artifactregistry.googleapis.com
  sqladmin.googleapis.com
  dns.googleapis.com
  monitoring.googleapis.com
  iap.googleapis.com
  iam.googleapis.com
  sts.googleapis.com
  orgpolicy.googleapis.com
)
readonly ROLES=(
  roles/compute.admin
  roles/iam.serviceAccountAdmin
  roles/iam.serviceAccountUser
  roles/cloudsql.admin
  roles/dns.admin
  roles/artifactregistry.admin
  roles/secretmanager.admin
  roles/secretmanager.secretAccessor
  roles/serviceusage.serviceUsageConsumer
  roles/resourcemanager.projectIamAdmin
  roles/servicedirectory.editor
  roles/monitoring.editor
  roles/logging.configWriter
  roles/iam.workloadIdentityPoolAdmin
)
readonly CALLER_ROLES=(
  roles/compute.osAdminLogin
  roles/iam.serviceAccountUser
  roles/iap.tunnelResourceAccessor
  roles/iam.workloadIdentityPoolAdmin
  roles/iam.serviceAccountKeyAdmin
  roles/secretmanager.secretVersionAdder
  roles/secretmanager.secretAccessor
)
readonly KEY_CREATION_CONSTRAINTS=(
  iam.disableServiceAccountKeyCreation
  iam.managed.disableServiceAccountKeyCreation
)
IAM_RETRY_PATTERN='does not exist|not found|NOT_FOUND|concurrent policy|Please retry'

usage() {
  cat <<'EOF'
Usage: gcp.sh [--no-interactive] [--help]

Prepares Google Cloud for GCP workloads. Run setup-backend.sh first; it creates the project and service account.
Interactive by default. --no-interactive reads the environment without prompting.
Zone comes from the config: mappings.gcp.regions[region].zones[zone].

BOOTSTRAP_PROJECT_ID       Default: gcp.project_id from the config
DEPLOYMENT_CONFIG          Default: <config-dir>/deployment.json
BOOTSTRAP_CONFIG_DIR       Default: ~/.config/kyiv-air
BOOTSTRAP_SSH_KEY          Default: ~/.ssh/google_compute_engine (private key; <path>.pub is registered with OS Login)
EOF
}

parse_options "$@"
require_commands gcloud jq awk
read_paths

# Reading parameters with defaults
BOOTSTRAP_PROJECT_ID=${BOOTSTRAP_PROJECT_ID:-$(config_value .gcp.project_id)}
prompt_shared BOOTSTRAP_PROJECT_ID
read_ssh_key "$DEFAULT_SSH_KEY"
require_vars BOOTSTRAP_PROJECT_ID DEPLOYMENT_CONFIG BOOTSTRAP_OUTPUT_DIR

prepare_dirs
ZONE=$(config_zone gcp)
readonly ZONE
readonly ENV_FILE=$BOOTSTRAP_OUTPUT_DIR/gcp.env
readonly ACCOUNT=$SERVICE_ACCOUNT_NAME@$BOOTSTRAP_PROJECT_ID.iam.gserviceaccount.com

require_ssh_key

# Checking user auth
caller=$(gcloud auth list --filter=status:ACTIVE --format='value(account)')
[[ -n "$caller" ]] || die 'Authenticate first with gcloud auth login.'

# Validating project, billing and service account
project=$(gcloud projects describe "$BOOTSTRAP_PROJECT_ID" --format=json 2>/dev/null) \
  || die "Project $BOOTSTRAP_PROJECT_ID not found. Run setup-backend.sh first."
jq -e '.lifecycleState == "ACTIVE"' <<< "$project" >/dev/null || die 'Project is not active.'
billing=$(gcloud billing projects describe "$BOOTSTRAP_PROJECT_ID" --format=json)
jq -e '.billingEnabled == true' <<< "$billing" >/dev/null || die 'Billing is not enabled. Run setup-backend.sh first.'
gcloud iam service-accounts describe "$ACCOUNT" --project="$BOOTSTRAP_PROJECT_ID" --format=json >/dev/null 2>&1 \
  || die "Service account $ACCOUNT not found. Run setup-backend.sh first."

# Enabling services
gcloud services enable "${SERVICES[@]}" --project="$BOOTSTRAP_PROJECT_ID" --quiet

# Checking that service account keys may be created (the k3s image puller needs one)
for constraint in "${KEY_CREATION_CONSTRAINTS[@]}"; do
  if ! policy=$(gcloud org-policies describe "$constraint" --effective --project="$BOOTSTRAP_PROJECT_ID" --format=json 2>/dev/null); then
    printf 'Warning: could not read org policy %s; make sure it is not enforced.\n' "$constraint" >&2
    continue
  fi
  if jq -e 'any(.spec.rules[]?; .enforce == true)' <<< "$policy" >/dev/null; then
    die "Org policy $constraint is enforced on $BOOTSTRAP_PROJECT_ID. Ansible can't create the image puller key until it is lifted for this project."
  fi
done

# Checking zone accessibility
gcloud compute zones describe "$ZONE" --project="$BOOTSTRAP_PROJECT_ID" --format='value(name)' >/dev/null

# Adding roles to service account
for role in "${ROLES[@]}"; do
  retry_iam gcloud projects add-iam-policy-binding "$BOOTSTRAP_PROJECT_ID" \
    --member="serviceAccount:$ACCOUNT" --role="$role" --condition=None --quiet
done

# Granting the caller SSH access through OS Login and IAP, and what Ansible needs for the k3s cluster:
# the pool's OIDC provider, the image puller key and its secret version
case "$caller" in
  *.gserviceaccount.com) caller_member=serviceAccount:$caller ;;
  *) caller_member=user:$caller ;;
esac
for role in "${CALLER_ROLES[@]}"; do
  retry_iam gcloud projects add-iam-policy-binding "$BOOTSTRAP_PROJECT_ID" \
    --member="$caller_member" --role="$role" --condition=None --quiet
done

# Registering the SSH public key with OS Login
public_key=$(awk '{ print $1, $2 }' "$BOOTSTRAP_SSH_KEY.pub")
profile=$(gcloud compute os-login describe-profile --format=json)
if ! jq -e --arg key "$public_key" 'any(.sshPublicKeys[]?.key; startswith($key))' <<< "$profile" >/dev/null; then
  gcloud compute os-login ssh-keys add --key-file="$BOOTSTRAP_SSH_KEY.pub" --project="$BOOTSTRAP_PROJECT_ID" --quiet >/dev/null
fi

# Saving environment
write_env_fragment "$ENV_FILE"

printf 'GCP ready: project %s\n' "$BOOTSTRAP_PROJECT_ID"
