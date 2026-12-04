#!/usr/bin/env bash
set -Eeuo pipefail

command -v aws >/dev/null && exit 0
command -v unzip >/dev/null || { apt-get update && apt-get install -y unzip; }
curl -fsSL https://awscli.amazonaws.com/v2/install.sh | bash -s -- --system --quiet
