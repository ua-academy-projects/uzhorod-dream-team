read_auth_key() {
  command -v aws >/dev/null || snap install aws-cli --classic >&2
  aws secretsmanager get-secret-value --secret-id "$AUTH_KEY_SECRET" --region "${AWS_REGION:?Set AWS_REGION in the startup environment.}" \
    --query SecretString --output text
}
