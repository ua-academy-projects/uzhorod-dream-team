# State in GCS: config.json storage.bucket (created by bootstrap/bootstrap.sh) under storage.state_prefix.
# Only OpenTofu >= 1.8 can use values in a backend block, Terraform cannot.
# The bucket must exist before `tofu init`; after changing bucket/prefix: tofu init -migrate-state
terraform {
  backend "gcs" {
    bucket = local.config.storage.bucket
    prefix = local.config.storage.state_prefix
  }
}
