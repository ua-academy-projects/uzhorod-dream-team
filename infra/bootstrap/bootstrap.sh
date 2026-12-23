#!/usr/bin/env bash

set -euo pipefail
cd "$(dirname "$0")"

GCP_APIS=(
  cloudresourcemanager.googleapis.com serviceusage.googleapis.com orgpolicy.googleapis.com
  iam.googleapis.com compute.googleapis.com storage.googleapis.com secretmanager.googleapis.com
  logging.googleapis.com monitoring.googleapis.com sqladmin.googleapis.com
  servicenetworking.googleapis.com artifactregistry.googleapis.com container.googleapis.com
)

GCP_ROLES=(
  roles/compute.admin roles/iam.serviceAccountAdmin roles/iam.serviceAccountUser
  roles/secretmanager.admin roles/storage.admin roles/resourcemanager.projectIamAdmin
  roles/serviceusage.serviceUsageConsumer roles/cloudsql.admin roles/servicenetworking.networksAdmin
  roles/logging.configWriter roles/monitoring.editor roles/container.clusterAdmin
)

AZURE_PROVIDERS=(
  Microsoft.Network Microsoft.Compute Microsoft.KeyVault Microsoft.ManagedIdentity
  Microsoft.DBforPostgreSQL Microsoft.ContainerRegistry Microsoft.ContainerService
  Microsoft.Insights Microsoft.OperationalInsights Microsoft.OperationsManagement
)

step() { echo; echo "==> $*"; }

retry() {
  for _ in $(seq 17); do "$@" 2>/dev/null && return 0; sleep 10; done
  "$@"
}


load_config() {
  [ -f bootstrap.env ] || { echo "infra/bootstrap/bootstrap.env is missing: cp bootstrap.env.example bootstrap.env and fill it in" >&2; exit 1; }
  set -a; source ./bootstrap.env; set +a
  for v in PROJECT_ID PROJECT_NAME BILLING_ACCOUNT MY_IP; do
    [ -n "${!v:-}" ] || { echo "bootstrap.env: $v is empty" >&2; exit 1; }
  done

  PREFIX=$(jq -er .prefix ../config.json)
  REGION=$(jq -er '.clouds.gcp.location.regions[.region]' ../config.json)
  SA="terraform@${PROJECT_ID}.iam.gserviceaccount.com"
  KEY_FILE="$PWD/terraform-key.json"
  P=(--project "$PROJECT_ID" --quiet)
}


gcp_setup() {
  step "GCP project ${PROJECT_ID}"
  gcloud projects describe "$PROJECT_ID" >/dev/null 2>&1 || gcloud projects create "$PROJECT_ID" --name="$PROJECT_NAME"
  gcloud billing projects link "$PROJECT_ID" --billing-account="$BILLING_ACCOUNT" >/dev/null
  gcloud services enable "${GCP_APIS[@]}" "${P[@]}"

  step "GCP state bucket gs://${PROJECT_ID}-tfstate"
  gcloud storage buckets describe "gs://${PROJECT_ID}-tfstate" "${P[@]}" >/dev/null 2>&1 \
    || gcloud storage buckets create "gs://${PROJECT_ID}-tfstate" "${P[@]}" --location="$REGION" \
         --uniform-bucket-level-access --public-access-prevention
  echo '{"rule":[{"action":{"type":"Delete"},"condition":{"numNewerVersions":20,"isLive":false}}]}' > lifecycle.json
  gcloud storage buckets update "gs://${PROJECT_ID}-tfstate" "${P[@]}" --versioning --lifecycle-file=lifecycle.json >/dev/null
  rm lifecycle.json

  step "GCP service account ${SA}"
  gcloud iam service-accounts describe "$SA" "${P[@]}" >/dev/null 2>&1 \
    || gcloud iam service-accounts create terraform "${P[@]}" --display-name=Terraform
  for role in "${GCP_ROLES[@]}"; do
    retry gcloud projects add-iam-policy-binding "$PROJECT_ID" --quiet --condition=None \
      --member="serviceAccount:$SA" --role="$role" >/dev/null
  done

  if [ ! -s "$KEY_FILE" ]; then
    (umask 077; retry gcloud iam service-accounts keys create "$KEY_FILE" --iam-account="$SA" "${P[@]}" >/dev/null)
  fi
}


aws_setup() {
  [ -n "${AWS_ADMIN_PROFILE:-}" ] || return 0
  local user="${PREFIX}-terraform"
  AWS_REGION=$(jq -er '.clouds.aws.location.regions[.region]' ../config.json)
  AWS_ACCOUNT=$(aws sts get-caller-identity --profile "$AWS_ADMIN_PROFILE" --query Account --output text)

  step "AWS IAM user ${user} in account ${AWS_ACCOUNT}"
  aws iam get-user --user-name "$user" --profile "$AWS_ADMIN_PROFILE" >/dev/null 2>&1 \
    || aws iam create-user --user-name "$user" --profile "$AWS_ADMIN_PROFILE" >/dev/null
  aws iam attach-user-policy --user-name "$user" --profile "$AWS_ADMIN_PROFILE" --policy-arn arn:aws:iam::aws:policy/AdministratorAccess

  if ! aws configure get aws_access_key_id --profile "$user" >/dev/null 2>&1; then
    local key_id secret
    read -r key_id secret < <(aws iam create-access-key --user-name "$user" --profile "$AWS_ADMIN_PROFILE" \
      --query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text)
    aws configure set aws_access_key_id "$key_id" --profile "$user"
    aws configure set aws_secret_access_key "$secret" --profile "$user"
  fi
  aws configure set region "$AWS_REGION" --profile "$user"
}


azure_setup() {
  [ -n "${AZURE_SUBSCRIPTION_ID:-}" ] || return 0
  local scope="/subscriptions/${AZURE_SUBSCRIPTION_ID}"

  step "Azure subscription ${AZURE_SUBSCRIPTION_ID}"
  az account set --subscription "$AZURE_SUBSCRIPTION_ID"
  for provider in "${AZURE_PROVIDERS[@]}"; do
    az provider register --namespace "$provider" --wait
  done

  step "Azure service principal ${PREFIX}-terraform, a new secret"
  local sp
  sp=$(az ad sp create-for-rbac --name "${PREFIX}-terraform" --role Contributor --scopes "$scope" -o json)
  AZURE_TENANT=$(jq -r .tenant <<<"$sp")
  AZURE_APP=$(jq -r .appId <<<"$sp")
  AZURE_SECRET=$(jq -r .password <<<"$sp")
  retry az role assignment create --assignee "$AZURE_APP" --role "Role Based Access Control Administrator" --scope "$scope" >/dev/null

  local location acr="${PREFIX//-/}"
  location=$(jq -er '.clouds.azure.location.regions[.region]' ../config.json)
  step "Azure container registry ${acr}.azurecr.io, in its own resource group: terraform destroy keeps the images"
  az group create --name "${PREFIX}-registry" --location "$location" -o none
  az acr show --name "$acr" -o none 2>/dev/null \
    || az acr create --name "$acr" --resource-group "${PREFIX}-registry" --location "$location" --sku Basic -o none
}


write_terraform_env() {
  step "infra/bootstrap/terraform.env"
  install -m 600 /dev/null terraform.env
  cat > terraform.env <<EOF
unset GOOGLE_IMPERSONATE_SERVICE_ACCOUNT GOOGLE_BACKEND_IMPERSONATE_SERVICE_ACCOUNT
export GOOGLE_APPLICATION_CREDENTIALS="${KEY_FILE}"
export TF_STATE_BUCKET="${PROJECT_ID}-tfstate"
export TF_VAR_project_id="${PROJECT_ID}"
export TF_VAR_my_ip="${MY_IP}"
EOF

  if [ -n "${AWS_ADMIN_PROFILE:-}" ]; then
    cat >> terraform.env <<EOF
export AWS_PROFILE="${PREFIX}-terraform"
export AWS_REGION="${AWS_REGION}"
export TF_VAR_aws_account_id="${AWS_ACCOUNT}"
EOF
  fi

  if [ -n "${AZURE_SUBSCRIPTION_ID:-}" ]; then
    cat >> terraform.env <<EOF
export ARM_TENANT_ID="${AZURE_TENANT}"
export ARM_CLIENT_ID="${AZURE_APP}"
export ARM_CLIENT_SECRET="${AZURE_SECRET}"
export ARM_SUBSCRIPTION_ID="${AZURE_SUBSCRIPTION_ID}"
export TF_VAR_azure_subscription_id="${AZURE_SUBSCRIPTION_ID}"
EOF
  fi
}


load_config
gcp_setup
aws_setup
azure_setup
write_terraform_env
echo
echo "Done: source infra/bootstrap/terraform.env && cd infra/envs/dev && terraform init -backend-config=\"bucket=\$TF_STATE_BUCKET\""
