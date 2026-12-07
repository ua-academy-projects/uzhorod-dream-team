#!/usr/bin/env bash
# bootstrap: only what OpenTofu cannot create for itself. Values come from ../config.json; bootstrap.env holds only billing / org.
#   GCP (always): project + billing, APIs, THE bucket of the project (state under storage.state_prefix, artifacts under
#                 storage.artifacts_prefix) and ONE service account (terraform) that OpenTofu impersonates.
#   AWS (when a VM of config.json is in AWS, or with --aws): ONE IAM role (<name>-terraform) that OpenTofu assumes.
# Everything else (VPCs, VMs, their service accounts / instance profiles and roles, secrets, ...) is OpenTofu.
# Idempotent: safe to re-run, and works against an already existing project / account.
#   bootstrap/bootstrap.sh [--aws]
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

APIS=(
  compute.googleapis.com
  iam.googleapis.com
  iamcredentials.googleapis.com # service account impersonation
  cloudresourcemanager.googleapis.com
  serviceusage.googleapis.com
  storage.googleapis.com
  sqladmin.googleapis.com
  servicenetworking.googleapis.com # private IP of Cloud SQL
  secretmanager.googleapis.com
  artifactregistry.googleapis.com
  logging.googleapis.com
  monitoring.googleapis.com
)

# wide on purpose: OpenTofu also manages IAM (modules/iam), Cloud SQL, secrets and monitoring
GCP_ROLES=(
  roles/compute.admin
  roles/storage.admin
  roles/iam.serviceAccountUser
  roles/iam.serviceAccountAdmin
  roles/resourcemanager.projectIamAdmin
  roles/cloudsql.admin
  roles/servicenetworking.networksAdmin
  roles/serviceusage.serviceUsageAdmin
  roles/secretmanager.admin
  roles/monitoring.admin     # alert policies, notification channels (modules/monitoring)
  roles/logging.configWriter # log-based metrics (modules/monitoring)
)

# the same idea in AWS: everything modules/*/aws create, IAM included (roles and instance profiles of the VMs)
AWS_POLICIES=(
  arn:aws:iam::aws:policy/AmazonEC2FullAccess # VPC, subnets, NAT, security groups, key pair, instances
  arn:aws:iam::aws:policy/ElasticLoadBalancingFullAccess
  arn:aws:iam::aws:policy/AmazonRDSFullAccess
  arn:aws:iam::aws:policy/SecretsManagerReadWrite
  arn:aws:iam::aws:policy/IAMFullAccess
  arn:aws:iam::aws:policy/AmazonSSMReadOnlyAccess # the Ubuntu AMI ids are SSM parameters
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
  STATE_PREFIX=$(cfg .storage.state_prefix)
  ARTIFACTS_PREFIX=$(cfg .storage.artifacts_prefix)
  AWS_REGION=$(jq -r '.providers.aws.region // empty' "$CONFIG")
  # the clouds in use, as main.tf: default_provider + the cloud of every instance (default: default_provider)
  CLOUDS=$(jq -r '.default_provider as $d | [$d] + [.instances[] | .cloud // $d] | unique | join(" ")' "$CONFIG")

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
  OUT_DIR=..
  AWS_ROLE_ARN=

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
  step "GCP 3. bucket gs://${BUCKET} (state: ${STATE_PREFIX}/, artifacts: ${ARTIFACTS_PREFIX}/)"
  # uniform access is required: the VMs may read the artifacts prefix only, through an IAM condition (modules/iam)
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
    || gcloud iam service-accounts create terraform "${P[@]}" --display-name="OpenTofu"

  for role in "${GCP_ROLES[@]}"; do
    echo "    ${role}"
    retry gcloud projects add-iam-policy-binding "$PROJECT_ID" --quiet --condition=None \
      --member="serviceAccount:$SA" --role="$role" >/dev/null
  done

  echo "    ${ME} may act as it (roles/iam.serviceAccountTokenCreator)"
  retry gcloud iam service-accounts add-iam-policy-binding "$SA" "${P[@]}" \
    --member="$ME" --role=roles/iam.serviceAccountTokenCreator >/dev/null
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
      --description "OpenTofu of ${NAME} (bootstrap/bootstrap.sh)" --tags Key=project,Value="$NAME" >/dev/null
  fi

  for policy in "${AWS_POLICIES[@]}"; do
    echo "    ${policy##*/}"
    aws iam attach-role-policy --role-name "$role" --policy-arn "$policy"
  done

  step "AWS 2. the role can be assumed"
  retry aws sts assume-role --role-arn "$AWS_ROLE_ARN" --role-session-name "${NAME}-bootstrap" \
    --duration-seconds 900 >/dev/null || die "could not assume ${AWS_ROLE_ARN}"
  echo "    ok (region ${AWS_REGION})"
}

# ---- output ------------------------------------------------------------------------------------------------------

write_terraform_env() {
  step "terraform.env in $(readlink -f "$OUT_DIR")"
  local env="$OUT_DIR/terraform.env"
  install -m 600 /dev/null "$env"
  {
    echo "# Generated by bootstrap/bootstrap.sh. Do NOT commit (git-ignored). Before OpenTofu (and ansible, which reads its outputs):"
    echo "#   source terraform.env"
    echo "# OpenTofu then acts AS ${SA} (impersonation: your login + short-lived tokens, no key file)"
    echo "export GOOGLE_IMPERSONATE_SERVICE_ACCOUNT=\"${SA}\""
    echo "export GOOGLE_BACKEND_IMPERSONATE_SERVICE_ACCOUNT=\"${SA}\""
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
  echo "bucket    gs://${BUCKET}   state: ${STATE_PREFIX}/   artifacts: ${ARTIFACTS_PREFIX}/"
  echo "tofu as   ${SA}"
  [ -z "$AWS_ROLE_ARN" ] || echo "aws role  ${AWS_ROLE_ARN}"
  echo
  echo "next:"
  echo "  gcloud storage cp bins/auth-provider-gcp gs://${BUCKET}/${ARTIFACTS_PREFIX}/   # credential provider of the nodes"
  echo "  source terraform.env && tofu init && tofu apply"
  echo "  cd ansible && ansible-playbook ian.main.site"
}

main() {
  local force_aws=false arg
  for arg in "$@"; do
    case $arg in
    --aws) force_aws=true ;;
    -h | --help) sed -n '2,8p' "$0"; exit 0 ;;
    *) die "unknown argument: $arg" ;;
    esac
  done

  load_config
  create_project
  enable_apis
  create_bucket
  create_service_account
  if $force_aws || [[ " $CLOUDS " == *" aws "* ]]; then
    aws_role
  else
    step "AWS: not in use (clouds: ${CLOUDS}), skipped; --aws prepares it anyway"
  fi
  write_terraform_env
  summary
}

main "$@"
