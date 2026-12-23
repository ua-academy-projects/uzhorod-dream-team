#!/usr/bin/env bash
# bootstrap: only what Terraform cannot create for itself. Values come from ../config.json; bootstrap.env holds only billing / org.
#   GCP (always): project + billing, APIs, THE bucket of the project (the state, under the prefix of backend.tf), ONE service account (terraform) that Terraform and Ansible impersonate.
#   AWS (when config.json has the cluster, a VM or the database there, or with --aws): ONE IAM role (<name>-terraform) that Terraform assumes.
#   Azure (the same, or with --azure): the resource providers of the subscription. Terraform works there as your own az login.
# Everything else (VPCs, VMs, their service accounts / instance profiles and roles, secrets, the Workload Identity pool, ...) is Terraform.
# Idempotent: safe to re-run, and works against an already existing project / account.
#   bootstrap/bootstrap.sh [--aws] [--azure]
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

APIS=(
  compute.googleapis.com
  container.googleapis.com # GKE (kubernetes.engine = managed)
  iam.googleapis.com
  iamcredentials.googleapis.com # service account impersonation
  cloudresourcemanager.googleapis.com
  serviceusage.googleapis.com
  storage.googleapis.com
  sqladmin.googleapis.com
  servicenetworking.googleapis.com # private IP of Cloud SQL
  secretmanager.googleapis.com
  sts.googleapis.com # Workload Identity Federation of the clusters
  artifactregistry.googleapis.com
  logging.googleapis.com
  monitoring.googleapis.com
)

# wide on purpose: Terraform also manages IAM (modules/iam), Cloud SQL, secrets and monitoring
GCP_ROLES=(
  roles/compute.admin
  roles/container.admin # GKE; not clusterAdmin: Ansible creates CRDs and ClusterRoles in the cluster
  roles/storage.admin
  roles/iam.serviceAccountUser
  roles/iam.serviceAccountAdmin
  roles/resourcemanager.projectIamAdmin
  roles/cloudsql.admin
  roles/servicenetworking.networksAdmin
  roles/serviceusage.serviceUsageAdmin
  roles/secretmanager.admin
  roles/iam.workloadIdentityPoolAdmin # the pool of the cluster (Terraform) and its OIDC provider (Ansible, ian.main.k3s tasks_from: wif)
  roles/monitoring.admin     # alert policies, notification channels (modules/monitoring)
  roles/logging.configWriter # log-based metrics (modules/monitoring)
)

# the same idea in AWS: everything modules/*/aws create, IAM included (roles and instance profiles of the VMs)
AWS_POLICIES=(
  arn:aws:iam::aws:policy/AmazonEC2FullAccess # VPC, subnets, NAT, security groups, key pair, instances
  arn:aws:iam::aws:policy/ElasticLoadBalancingFullAccess
  arn:aws:iam::aws:policy/AmazonRDSFullAccess
  arn:aws:iam::aws:policy/IAMFullAccess
  arn:aws:iam::aws:policy/AmazonSSMReadOnlyAccess # the Ubuntu AMI ids are SSM parameters
)
# EKS (modules/kubernetes/aws) has no managed policy with full access: an inline one. The roles it passes to EKS are covered by
# IAMFullAccess; the kubeconfig (ansible) reads the cluster with the same role
AWS_INLINE_POLICY=eks
AWS_INLINE_DOCUMENT='{"Version": "2012-10-17", "Statement": [{"Effect": "Allow", "Action": "eks:*", "Resource": "*"}]}'

# Azure: the namespaces of everything modules/*/azure create, whatever the engine. azurerm 5 registers none by itself
# (resource_provider_registrations = none). Not here: Authorization, Resources and Portal, which need no registration
AZURE_PROVIDERS=(
  Microsoft.Network          # VNet, NAT gateway, security groups, load balancers, private endpoint
  Microsoft.Compute          # VMs, disks, the nodes of AKS
  Microsoft.ManagedIdentity  # the identity of AKS
  Microsoft.ContainerService # AKS (kubernetes.engine = managed)
  Microsoft.DBforPostgreSQL  # managed_db
  Microsoft.Insights         # data collection endpoint and rule (managed Prometheus, modules/monitoring/azure)
  Microsoft.Monitor          # Azure Monitor workspace
  Microsoft.AlertsManagement # the recording rules of Prometheus
)

step() { echo; echo "==> $*"; }
die() { echo "error: $*" >&2; exit 1; }

# IAM changes right after creating a principal can fail until it propagates
retry() {
  local n
  for n in 1 2 3 4 5 6; do
    "$@" && return 0
    [ "$n" = 6 ] || { echo "  retrying in $((n * 5))s..." >&2; sleep $((n * 5)); }
  done
  return 1
}

CONFIG=../config.json
cfg() { jq -er "$1" "$CONFIG" || die "config.json: $1 is missing"; }

load_config() {
  command -v gcloud >/dev/null || die "gcloud is not installed"
  command -v jq >/dev/null || die "jq is not installed"
  [ -f "$CONFIG" ] || die "$CONFIG not found"

  NAME=$(cfg .name)
  PROJECT_ID=$(cfg .providers.gcp.project_id)
  REGION=$(cfg .providers.gcp.region)
  BUCKET=$(cfg .storage.bucket)
  AWS_REGION=$(jq -r '.providers.aws.region // empty' "$CONFIG")
  # the clouds in use, as main.tf: default_provider + the cloud of every instance and of the database (default: default_provider)
  CLOUDS=$(jq -r '.default_provider as $d | [$d] + [(.instances // {})[] | .cloud // $d]
    + (if .managed_db.enabled then [.managed_db.cloud // $d] else [] end) | unique | join(" ")' "$CONFIG")

  # optional: only needed to create the project or to link billing
  if [ -f bootstrap.env ]; then
    set -a
    # shellcheck disable=SC1091
    . ./bootstrap.env
    set +a
  fi
  PROJECT_NAME=${PROJECT_NAME:-$PROJECT_ID}

  SA="terraform@${PROJECT_ID}.iam.gserviceaccount.com"
  P=(--project "$PROJECT_ID" --quiet)
  REPOSITORY=osm # the images of charts/osm, local.repository of main.tf
  OUT_DIR=..
  AWS_ROLE_ARN=
  AZURE_SUBSCRIPTION_ID=

  ACCOUNT=$(gcloud config get-value account 2>/dev/null || true)
  [ -n "$ACCOUNT" ] || die "no active gcloud account, run: gcloud auth login"
  case $ACCOUNT in
  *.gserviceaccount.com) ME="serviceAccount:$ACCOUNT" ;;
  *) ME="user:$ACCOUNT" ;;
  esac
}

# ---- GCP ---------------------------------------------------------------------------------------------------------

create_project() {
  step "GCP 1. project ${PROJECT_ID} (as ${ACCOUNT})"
  if gcloud projects describe "$PROJECT_ID" >/dev/null 2>&1; then
    echo "    exists"
  else
    [ -n "${BILLING_ACCOUNT:-}" ] || die "the project does not exist: set BILLING_ACCOUNT (and ORG_ID, if any) in bootstrap/bootstrap.env"
    gcloud projects create "$PROJECT_ID" --name="$PROJECT_NAME" ${ORG_ID:+--organization="$ORG_ID"} \
      || die "could not create the project (with an organization you need roles/resourcemanager.projectCreator on it)"
  fi
  # linking again counts against the billing account's project quota, so only link when needed
  if [ "$(gcloud billing projects describe "$PROJECT_ID" --format='value(billingEnabled)' 2>/dev/null)" = True ]; then
    echo "    billing enabled"
  else
    [ -n "${BILLING_ACCOUNT:-}" ] || die "billing is not enabled on ${PROJECT_ID}: set BILLING_ACCOUNT in bootstrap/bootstrap.env"
    gcloud billing projects link "$PROJECT_ID" --billing-account="$BILLING_ACCOUNT" >/dev/null
  fi
}

enable_apis() {
  step "GCP 2. APIs"
  gcloud services enable "${APIS[@]}" "${P[@]}"
}

create_bucket() {
  step "GCP 3. bucket gs://${BUCKET} (the state, see backend.tf)"
  # uniform access, no public access: the state holds the secrets; nothing but terraform@ (and the owners) reads it
  gcloud storage buckets describe "gs://$BUCKET" "${P[@]}" >/dev/null 2>&1 \
    || gcloud storage buckets create "gs://$BUCKET" "${P[@]}" --location="$REGION" \
      --uniform-bucket-level-access --public-access-prevention

  # keep the last 20 noncurrent versions of every object (the state), never the live one
  local lifecycle
  lifecycle=$(mktemp)
  echo '{"rule":[{"action":{"type":"Delete"},"condition":{"numNewerVersions":20,"isLive":false}}]}' >"$lifecycle"
  gcloud storage buckets update "gs://$BUCKET" "${P[@]}" --versioning --uniform-bucket-level-access \
    --public-access-prevention --lifecycle-file="$lifecycle" >/dev/null
  rm -f "$lifecycle"
}

create_service_account() {
  step "GCP 4. service account ${SA}"
  gcloud iam service-accounts describe "$SA" "${P[@]}" >/dev/null 2>&1 \
    || gcloud iam service-accounts create terraform "${P[@]}" --display-name="Terraform"

  for role in "${GCP_ROLES[@]}"; do
    echo "    ${role}"
    retry gcloud projects add-iam-policy-binding "$PROJECT_ID" --quiet --condition=None \
      --member="serviceAccount:$SA" --role="$role" >/dev/null
  done

  echo "    ${ME} may act as it (roles/iam.serviceAccountTokenCreator)"
  retry gcloud iam service-accounts add-iam-policy-binding "$SA" "${P[@]}" \
    --member="$ME" --role=roles/iam.serviceAccountTokenCreator >/dev/null
}

# Terraform grants the clusters read access to the repository of the images; only this repository, not the project
grant_repository_admin() {
  step "GCP 5. ${SA} manages the IAM of the Artifact Registry repository ${REPOSITORY}"
  if gcloud artifacts repositories describe "$REPOSITORY" --location="$REGION" "${P[@]}" >/dev/null 2>&1; then
    retry gcloud artifacts repositories add-iam-policy-binding "$REPOSITORY" --location="$REGION" "${P[@]}" \
      --member="serviceAccount:$SA" --role=roles/artifactregistry.admin >/dev/null
  else
    echo "warning: no repository ${REPOSITORY} in ${REGION}: create it, push the images, run bootstrap again" >&2
  fi
}

# Editor reads and writes the bucket, so whoever runs as the default service account can read the state (the secrets are in
# it) or change it. Only reported: removing a role is your decision.
check_default_service_account() {
  local number member
  number=$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')
  member="serviceAccount:${number}-compute@developer.gserviceaccount.com"
  [ -n "$(gcloud projects get-iam-policy "$PROJECT_ID" --flatten='bindings[].members' \
    --filter="bindings.role=roles/editor AND bindings.members=${member}" --format='value(bindings.role)')" ] || return 0
  echo
  echo "warning: the default compute service account is an Editor and can write to the state bucket. Remove the role:" >&2
  echo "  gcloud projects remove-iam-policy-binding ${PROJECT_ID} --member=${member} --role=roles/editor" >&2
}

# ---- AWS ---------------------------------------------------------------------------------------------------------

aws_role() {
  command -v aws >/dev/null || die "AWS is in use but the aws CLI is not installed"
  [ -n "$AWS_REGION" ] || die "config.json: providers.aws.region is missing"
  local identity account caller principal trust role
  identity=$(aws sts get-caller-identity --output json) \
    || die "no AWS credentials: aws configure / aws sso login, or set AWS_PROFILE"
  account=$(jq -r .Account <<<"$identity")
  caller=$(jq -r .Arn <<<"$identity")
  role="${NAME}-terraform"
  AWS_ROLE_ARN="arn:aws:iam::${account}:role/${role}"

  step "AWS 1. role ${AWS_ROLE_ARN} (as ${caller})"
  # an IAM user can be the principal itself; a session of a role (SSO, assumed role) cannot: then the account, which leaves
  # it to the IAM policies of the account who may assume the role
  case $caller in
  arn:aws:iam::*:user/*) principal=$caller ;;
  *) principal="arn:aws:iam::${account}:root" ;;
  esac
  trust=$(jq -nc --arg p "$principal" \
    '{Version: "2012-10-17", Statement: [{Effect: "Allow", Principal: {AWS: $p}, Action: "sts:AssumeRole"}]}')

  if aws iam get-role --role-name "$role" >/dev/null 2>&1; then
    echo "    exists, trust: ${principal}"
    aws iam update-assume-role-policy --role-name "$role" --policy-document "$trust"
  else
    echo "    trust: ${principal}"
    aws iam create-role --role-name "$role" --assume-role-policy-document "$trust" \
      --description "Terraform of ${NAME} (bootstrap/bootstrap.sh)" --tags Key=project,Value="$NAME" >/dev/null
  fi

  for policy in "${AWS_POLICIES[@]}"; do
    echo "    ${policy##*/}"
    aws iam attach-role-policy --role-name "$role" --policy-arn "$policy"
  done
  echo "    ${AWS_INLINE_POLICY} (inline: eks:*)"
  aws iam put-role-policy --role-name "$role" --policy-name "$AWS_INLINE_POLICY" --policy-document "$AWS_INLINE_DOCUMENT"

  step "AWS 2. the role can be assumed"
  retry aws sts assume-role --role-arn "$AWS_ROLE_ARN" --role-session-name "${NAME}-bootstrap" \
    --duration-seconds 900 >/dev/null || die "could not assume ${AWS_ROLE_ARN}"
  echo "    ok (region ${AWS_REGION})"
}

# ---- Azure -------------------------------------------------------------------------------------------------------

# Needs Contributor or Owner on the subscription. A registration is free and stays after terraform destroy
azure_providers() {
  command -v az >/dev/null || die "Azure is in use but the az CLI is not installed"
  local namespace state
  local -a pending=() S
  # the subscription of the provider "azurerm" (main.tf), not whichever one az has as the default
  AZURE_SUBSCRIPTION_ID=$(cfg .providers.azure.subscription_id)
  S=(--subscription "$AZURE_SUBSCRIPTION_ID" --only-show-errors)
  az account show "${S[@]}" >/dev/null \
    || die "no access to the subscription ${AZURE_SUBSCRIPTION_ID} (providers.azure.subscription_id): az login"

  step "Azure 1. resource providers of the subscription ${AZURE_SUBSCRIPTION_ID}"
  # start them all, then wait: each takes a minute or more
  for namespace in "${AZURE_PROVIDERS[@]}"; do
    state=$(az provider show --namespace "$namespace" "${S[@]}" --query registrationState --output tsv) \
      || die "could not read the state of ${namespace}"
    echo "    ${namespace}: ${state}"
    [ "$state" != Registered ] || continue
    az provider register --namespace "$namespace" "${S[@]}" >/dev/null \
      || die "could not register ${namespace} (you need Contributor or Owner on the subscription)"
    pending+=("$namespace")
  done
  for namespace in "${pending[@]}"; do
    echo "    waiting for ${namespace}"
    az provider register --namespace "$namespace" "${S[@]}" --wait >/dev/null || die "${namespace} is not registered"
  done
}

# ---- output ------------------------------------------------------------------------------------------------------

write_terraform_env() {
  step "terraform.env in $(readlink -f "$OUT_DIR")"
  local env="$OUT_DIR/terraform.env"
  install -m 600 /dev/null "$env"
  {
    echo "# Generated by bootstrap/bootstrap.sh. Do NOT commit (git-ignored). Before Terraform (and ansible, which reads its outputs):"
    echo "#   source terraform.env"
    echo "# Terraform then acts AS ${SA} (impersonation: your login + short-lived tokens, no key file)"
    echo "export GOOGLE_IMPERSONATE_SERVICE_ACCOUNT=\"${SA}\""
    echo "export GOOGLE_BACKEND_IMPERSONATE_SERVICE_ACCOUNT=\"${SA}\""
    echo "# Ansible passes it to gcloud (--impersonate-service-account) for the Workload Identity provider of the cluster"
    echo "export OSM_GCP_ADMIN_SA=\"${SA}\""
    if [ -n "$AWS_ROLE_ARN" ]; then
      echo "# ... and in AWS it assumes this role with your AWS credentials (provider \"aws\" in main.tf)"
      echo "export TF_VAR_aws_role_arn=\"${AWS_ROLE_ARN}\""
    fi
  } >"$env"
}

summary() {
  echo
  echo "==> done"
  echo
  echo "project   ${PROJECT_ID} (${REGION})"
  echo "bucket    gs://${BUCKET}   state: see backend.tf"
  echo "terraform as ${SA}"
  [ -z "$AWS_ROLE_ARN" ] || echo "aws role  ${AWS_ROLE_ARN}"
  [ -z "$AZURE_SUBSCRIPTION_ID" ] || echo "azure     ${AZURE_SUBSCRIPTION_ID} (resource providers registered)"
  echo
  echo "next:"
  echo "  source terraform.env"
  echo "  terraform init && terraform apply"
  echo "  cd ansible && ansible-playbook ian.main.site"
}

main() {
  local force_aws=false force_azure=false arg
  for arg in "$@"; do
    case $arg in
    --aws) force_aws=true ;;
    --azure) force_azure=true ;;
    -h | --help) sed -n '2,8p' "$(basename "$0")"; exit 0 ;;
    *) die "unknown argument: $arg" ;;
    esac
  done

  load_config
  create_project
  enable_apis
  create_bucket
  create_service_account
  grant_repository_admin
  check_default_service_account
  if $force_aws || [[ " $CLOUDS " == *" aws "* ]]; then
    aws_role
  else
    step "AWS: not in use (clouds: ${CLOUDS}), skipped; --aws prepares it anyway"
  fi
  if $force_azure || [[ " $CLOUDS " == *" azure "* ]]; then
    azure_providers
  else
    step "Azure: not in use (clouds: ${CLOUDS}), skipped; --azure prepares it anyway"
  fi
  write_terraform_env
  summary
}

main "$@"
