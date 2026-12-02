set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

if [ -n "$(git status --porcelain -- services/)" ]; then
  echo "services/ has changes that are not committed: commit them first (the tag is the commit)." >&2
  git status --short -- services/ >&2
  exit 1
fi

tag=$(git rev-parse --short HEAD)
region=$(jq -r '.clouds.gcp.location.regions[.region]' infra/config.json)
services="$*"

echo "Images: ${services:-all of services/}  tag: ${tag}  region: ${region}"
gcloud beta builds submit --config cloudbuild.yaml \
  --substitutions="_SERVICES=${services},_TAG=${tag},_REGION=${region}" .

echo
echo "Built with tag ${tag}: put it into infra/config.json \"images\" for ${services:-every image}."
