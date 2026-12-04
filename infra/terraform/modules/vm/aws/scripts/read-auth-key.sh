#!/usr/bin/env bash
set -Eeuo pipefail

exec aws secretsmanager get-secret-value --secret-id "${AUTH_KEY_SECRET:?Set AUTH_KEY_SECRET in the startup environment.}" \
  --region "${AWS_REGION:?Set AWS_REGION in the startup environment.}" --query SecretString --output text
