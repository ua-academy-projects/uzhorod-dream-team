#!/usr/bin/env bash
set -Eeuo pipefail

exec /opt/google-cloud-sdk/bin/gcloud secrets versions access latest --secret="${AUTH_KEY_SECRET:?Set AUTH_KEY_SECRET in the startup environment.}" \
  --project="${PROJECT_ID:?Set PROJECT_ID in the startup environment.}"
