#!/usr/bin/env bash
set -Eeuo pipefail

[[ -x /opt/google-cloud-sdk/bin/gcloud ]] || curl -fsSL https://sdk.cloud.google.com | bash -s -- --disable-prompts --install-dir=/opt
