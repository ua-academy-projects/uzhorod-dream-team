read_auth_key() {
  command -v gcloud >/dev/null || snap install google-cloud-cli --classic >&2
  gcloud secrets versions access latest --secret="$AUTH_KEY_SECRET" --project="${PROJECT_ID:?Set PROJECT_ID in the startup environment.}"
}
