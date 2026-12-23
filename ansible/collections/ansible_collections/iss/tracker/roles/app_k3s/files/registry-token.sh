#!/bin/bash
set -euo pipefail
umask 077
api=/var/run/secrets/kubernetes.io/serviceaccount
gcloud auth login --cred-file="$GOOGLE_APPLICATION_CREDENTIALS" --quiet >/dev/null 2>&1
token=$(gcloud auth print-access-token)
[[ -n $token ]] || { echo "registry-token: empty access token" >&2; exit 1; }
auth=$(printf 'oauth2accesstoken:%s' "$token" | base64 -w0)
config=$(printf '{"auths":{"%s":{"auth":"%s"}}}' "$ISS_REGISTRY_HOST" "$auth" | base64 -w0)
printf 'Authorization: Bearer %s\n' "$(cat "$api/token")" > /tmp/auth-header
for ns in $ISS_NAMESPACES; do
  printf '{"data":{".dockerconfigjson":"%s"}}' "$config" | curl -sS --fail -o /dev/null -X PATCH \
    --cacert "$api/ca.crt" -H @/tmp/auth-header -H 'Content-Type: application/merge-patch+json' \
    --data-binary @- "https://kubernetes.default.svc/api/v1/namespaces/$ns/secrets/gar-pull"
  echo "registry-token: gar-pull updated in $ns"
done
rm -f /tmp/auth-header
