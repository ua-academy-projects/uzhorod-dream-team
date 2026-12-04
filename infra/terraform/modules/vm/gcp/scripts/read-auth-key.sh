read_auth_key() {
  if ! command -v gcloud >/dev/null; then
    [[ -x /opt/google-cloud-sdk/bin/gcloud ]] || curl -fsSL https://sdk.cloud.google.com | bash -s -- --disable-prompts --install-dir=/opt >&2
    export PATH=$PATH:/opt/google-cloud-sdk/bin
  fi
  gcloud secrets versions access latest --secret="$AUTH_KEY_SECRET" --project="${PROJECT_ID:?Set PROJECT_ID in the startup environment.}"
}
