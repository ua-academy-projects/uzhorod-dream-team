#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/lib.sh"
as_user

need jq
config_check
[[ $# -eq 0 ]] || die "usage: $0 (the auth key is read from stdin)"
prefix=$(cfg .project.name_prefix)
mapfile -t targets < <(jq -r '.clouds | to_entries[] | select(.value.bastion) | .key' < "$CONFIG")
[[ ${#targets[@]} -gt 0 ]] || die "no cloud has a bastion"

for c in "${targets[@]}"; do
  case $c in
    gcp)
      need gcloud
      PROJECT=$(project_id) || exit 1
      ;;
    aws)
      need aws
      read -r AWS_REGION_NAME _ <<< "$(cloud_location aws)"
      [[ -n $AWS_REGION_NAME ]] || die "project.region (or clouds.aws.place.region) must name a region of clouds.aws.region"
      ;;
    azure)
      need az
      VAULT=$(az keyvault list --subscription "$(cfg .clouds.azure.subscription_id)" --query "[?tags.\"iss-prefix\"=='$prefix'].name | [0]" -o tsv)
      [[ -n $VAULT ]] || die "No Key Vault with tag iss-prefix=$prefix: run terraform -chdir=infra apply first."
      ;;
  esac
done

if [[ -t 0 ]]; then
  read -rsp "Tailscale auth key: " value
  echo
else
  IFS= read -r value || true
fi
value=${value%$'\r'}
[[ -n $value ]] || die "empty auth key"
[[ $value =~ [[:space:]] ]] && die "the auth key must not contain whitespace"

for c in "${targets[@]}"; do
  case $c in
    gcp)
      secret=$(cfg '.tailscale.gcp_secret // "TAILSCALE_AUTH_KEY"')
      printf '%s' "$value" | gcloud secrets versions add "$secret" --data-file=- --project "$PROJECT" >/dev/null
      echo "gcp: added a new version of secret $secret"
      ;;
    aws)
      parameter=$(cfg '.tailscale.aws_parameter // "/iss/tailscale-auth-key"')
      printf '%s' "$value" | aws ssm put-parameter --profile "$(cfg .clouds.aws.profile)" --region "$AWS_REGION_NAME" \
        --name "$parameter" --type SecureString --overwrite --value file:///dev/stdin >/dev/null
      echo "aws: wrote SSM parameter $parameter in $AWS_REGION_NAME"
      ;;
    azure)
      name=$(cfg '.tailscale.azure_secret // "tailscale-auth-key"')
      printf '%s' "$value" | az keyvault secret set --subscription "$(cfg .clouds.azure.subscription_id)" --vault-name "$VAULT" \
        --name "$name" --file /dev/stdin --encoding utf-8 >/dev/null
      echo "azure: set secret $name in Key Vault $VAULT"
      ;;
  esac
done
