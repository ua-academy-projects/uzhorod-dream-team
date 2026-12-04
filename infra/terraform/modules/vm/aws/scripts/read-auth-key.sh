read_auth_key() {
  if ! command -v aws >/dev/null; then
    command -v unzip >/dev/null || { apt-get update && apt-get install -y unzip; } >&2
    curl -fsSL https://awscli.amazonaws.com/v2/install.sh | bash -s -- --system --quiet >&2
  fi
  aws secretsmanager get-secret-value --secret-id "$AUTH_KEY_SECRET" --region "${AWS_REGION:?Set AWS_REGION in the startup environment.}" \
    --query SecretString --output text
}
