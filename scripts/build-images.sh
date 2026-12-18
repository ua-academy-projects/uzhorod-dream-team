#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
git diff --quiet HEAD -- services/ || { echo "Commit services/ first: the tag is the commit." >&2; exit 1; }

tag=$(git rev-parse --short HEAD)
prefix=$(jq -er .prefix infra/config.json)
gar="$(jq -er '.clouds.gcp.location.regions[.region]' infra/config.json)-docker.pkg.dev"
acr="${prefix//-/}.azurecr.io"
ecr="${TF_VAR_aws_account_id}.dkr.ecr.${AWS_REGION}.amazonaws.com"

gcloud auth configure-docker "$gar" --quiet
az acr login --name "${prefix//-/}"
aws ecr get-login-password | docker login --username AWS --password-stdin "$ecr"

for dir in services/*/; do
  service=$(basename "$dir")
  docker build --tag "${prefix}/${service}:${tag}" "$dir"
  for registry in "${gar}/$(jq -er .project_id "$GOOGLE_APPLICATION_CREDENTIALS")" "$acr" "$ecr"; do
    docker tag "${prefix}/${service}:${tag}" "${registry}/${prefix}/${service}:${tag}"
    docker push "${registry}/${prefix}/${service}:${tag}"
  done
done

echo "Put ${tag} into infra/config.json \"images\""
