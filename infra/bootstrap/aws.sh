#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
export AWS_PAGER=""

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Defaults
readonly DEFAULT_SSH_KEY=$HOME/.ssh/id_ed25519
readonly DEFAULT_TERRAFORM_PROFILE=kyiv-air-terraform
readonly DEFAULT_KEY_PAIR=kyiv-air
readonly DEFAULT_REMOTE_USER=ubuntu

# Terraform role
readonly MANAGED_POLICIES=(
  AmazonEC2FullAccess
  AmazonRDSFullAccess
  AmazonEC2ContainerRegistryFullAccess
  SecretsManagerReadWrite
  CloudWatchFullAccessV2
  CloudWatchLogsFullAccess
)
IAM_RETRY_PATTERN='NoSuchEntity|ConcurrentModification|InvalidClientTokenId|is not authorized to perform: sts:AssumeRole'

# Paths
readonly POLICY_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/aws" && pwd)

usage() {
  cat <<'EOF'
Usage: aws.sh [--no-interactive] [--help]

Prepares an AWS account for AWS workloads. Terraform state lives in the GCS backend (setup-backend.sh).
Interactive by default. --no-interactive reads the environment without prompting.
Region and zone come from the config: mappings.aws.regions[region].name and mappings.aws.regions[region].zones[zone].
Workload roles and instance profiles Terraform may manage live under the IAM path /<name_prefix>/.

BOOTSTRAP_AWS_PROFILE        AWS CLI profile you sign in with (SSO recommended). Default: $AWS_PROFILE or default
BOOTSTRAP_TERRAFORM_PROFILE  AWS CLI profile written to ~/.aws/config that assumes the Terraform role. Default: kyiv-air-terraform
BOOTSTRAP_KEY_PAIR           EC2 key pair name for the VMs. Default: kyiv-air
BOOTSTRAP_REMOTE_USER        SSH user of the VM image. Default: ubuntu
DEPLOYMENT_CONFIG            Default: <config-dir>/deployment.json
BOOTSTRAP_CONFIG_DIR         Default: ~/.config/kyiv-air
BOOTSTRAP_SSH_KEY            Default: ~/.ssh/id_ed25519 (private key; <path>.pub is imported as the EC2 key pair)
EOF
}

aws_() {
  aws --profile "$BOOTSTRAP_AWS_PROFILE" --region "$REGION" "$@"
}

parse_options "$@"
require_commands aws jq awk
read_paths

# Reading profile & region
BOOTSTRAP_AWS_PROFILE=${BOOTSTRAP_AWS_PROFILE:-${AWS_PROFILE:-default}}
prompt_all BOOTSTRAP_AWS_PROFILE
require_vars BOOTSTRAP_AWS_PROFILE DEPLOYMENT_CONFIG BOOTSTRAP_OUTPUT_DIR
NAME_PREFIX=$(config_value .name_prefix)
[[ -n "$NAME_PREFIX" ]] || die "$CONFIG_FILE needs name_prefix."
ROLE_NAME=$NAME_PREFIX-terraform
REGION=$(config_region aws)
ZONE=$(config_zone aws)
readonly NAME_PREFIX ROLE_NAME REGION ZONE
[[ "$REGION" =~ ^[a-z]{2}(-[a-z]+)+-[0-9]$ ]] || die "mappings.aws.regions resolves to an invalid AWS region: $REGION"

# Checking user auth
identity=$(aws_ sts get-caller-identity --output json 2>&1) \
  || die "Cannot authenticate with profile $BOOTSTRAP_AWS_PROFILE. For SSO profiles run: aws sso login --profile $BOOTSTRAP_AWS_PROFILE"
account_id=$(jq -er '.Account' <<< "$identity")
caller_arn=$(jq -er '.Arn' <<< "$identity")
[[ "$caller_arn" != *':root' ]] || die 'Do not bootstrap as the root user; it cannot assume roles. Use an IAM Identity Center or IAM user profile.'
[[ "$caller_arn" != *":assumed-role/$ROLE_NAME/"* ]] \
  || die "Profile $BOOTSTRAP_AWS_PROFILE signs in as the $ROLE_NAME role that bootstrap manages. Set BOOTSTRAP_AWS_PROFILE to your own sign-in profile (env.sh sets AWS_PROFILE to the Terraform role)."

# Reading parameters with defaults
BOOTSTRAP_TERRAFORM_PROFILE=${BOOTSTRAP_TERRAFORM_PROFILE:-$DEFAULT_TERRAFORM_PROFILE}
BOOTSTRAP_KEY_PAIR=${BOOTSTRAP_KEY_PAIR:-$DEFAULT_KEY_PAIR}
BOOTSTRAP_REMOTE_USER=${BOOTSTRAP_REMOTE_USER:-$DEFAULT_REMOTE_USER}
prompt_all BOOTSTRAP_TERRAFORM_PROFILE BOOTSTRAP_KEY_PAIR BOOTSTRAP_REMOTE_USER
read_ssh_key "$DEFAULT_SSH_KEY"
[[ "$ZONE" == "$REGION"[a-z] ]] || die "mappings.aws.regions.<region>.zones resolves to $ZONE, which is not a zone of $REGION."

prepare_dirs
readonly ENV_FILE=$BOOTSTRAP_OUTPUT_DIR/aws.env
readonly ROLE_ARN=arn:aws:iam::$account_id:role/$ROLE_NAME

require_ssh_key

# Validating region & zone
opt_in=$(aws_ ec2 describe-regions --all-regions --region-names "$REGION" --query 'Regions[0].OptInStatus' --output text)
[[ "$opt_in" != 'not-opted-in' ]] || die "Region $REGION is not enabled for this account. Enable it under Account > AWS Regions."
zone_state=$(aws_ ec2 describe-availability-zones --zone-names "$ZONE" --query 'AvailabilityZones[0].State' --output text)
[[ "$zone_state" == 'available' ]] || die "Zone $ZONE is not available."

# Creating Terraform role
trust_policy=$(jq -cn --arg account_id "$account_id" -f "$POLICY_DIR/trust-policy.jq")
if aws_ iam get-role --role-name "$ROLE_NAME" >/dev/null 2>&1; then
  aws_ iam update-assume-role-policy --role-name "$ROLE_NAME" --policy-document "$trust_policy"
else
  aws_ iam create-role --role-name "$ROLE_NAME" --assume-role-policy-document "$trust_policy" \
    --description 'Kyiv Air Terraform deployment' --max-session-duration 3600 --tags "Key=project,Value=$NAME_PREFIX" >/dev/null
fi

# Adding policies to Terraform role
for policy in "${MANAGED_POLICIES[@]}"; do
  retry_iam aws_ iam attach-role-policy --role-name "$ROLE_NAME" --policy-arn "arn:aws:iam::aws:policy/$policy"
done
inline_policy=$(jq -cn --arg account_id "$account_id" --arg name_prefix "$NAME_PREFIX" -f "$POLICY_DIR/terraform-role-policy.jq")
retry_iam aws_ iam put-role-policy --role-name "$ROLE_NAME" --policy-name "$ROLE_NAME" --policy-document "$inline_policy"

# Importing the SSH public key as the EC2 key pair
public_key=$(awk '{ print $1, $2 }' "$BOOTSTRAP_SSH_KEY.pub")
existing_key=$(aws_ ec2 describe-key-pairs --key-names "$BOOTSTRAP_KEY_PAIR" --include-public-key \
  --query 'KeyPairs[0].PublicKey' --output text 2>/dev/null || true)
if [[ -z "$existing_key" || "$existing_key" == None ]]; then
  aws_ ec2 import-key-pair --key-name "$BOOTSTRAP_KEY_PAIR" --public-key-material "fileb://$BOOTSTRAP_SSH_KEY.pub" \
    --tag-specifications "ResourceType=key-pair,Tags=[{Key=project,Value=$NAME_PREFIX}]" >/dev/null
elif [[ "$(awk '{ print $1, $2 }' <<< "$existing_key")" != "$public_key" ]]; then
  die "Key pair $BOOTSTRAP_KEY_PAIR already exists with a different public key. Set BOOTSTRAP_KEY_PAIR or BOOTSTRAP_SSH_KEY."
fi

# Writing the Terraform role profile to ~/.aws/config
aws configure set role_arn "$ROLE_ARN" --profile "$BOOTSTRAP_TERRAFORM_PROFILE"
aws configure set source_profile "$BOOTSTRAP_AWS_PROFILE" --profile "$BOOTSTRAP_TERRAFORM_PROFILE"
aws configure set region "$REGION" --profile "$BOOTSTRAP_TERRAFORM_PROFILE"

# Validating the Terraform role can be assumed
IAM_RETRY_PATTERN="$IAM_RETRY_PATTERN|AccessDenied" retry_iam \
  aws --profile "$BOOTSTRAP_TERRAFORM_PROFILE" sts get-caller-identity --output json

# Saving new config and environment
update_config --arg account "$account_id" --arg key_pair "$BOOTSTRAP_KEY_PAIR" '.aws.account_id = $account | .aws.key_pair = $key_pair'
write_env_fragment "$ENV_FILE" "AWS_PROFILE=$BOOTSTRAP_TERRAFORM_PROFILE" "AWS_REGION=$REGION" \
  "KYIV_AIR_AWS_REMOTE_USER=$BOOTSTRAP_REMOTE_USER"

printf 'AWS ready: account %s, role %s\n' "$account_id" "$ROLE_NAME"
