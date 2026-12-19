# State in GCS, in the bucket bootstrap/bootstrap.sh creates (config.json storage.bucket).
# A backend block cannot read config.json: after changing the bucket or the prefix edit this file and run `terraform init -reconfigure`.
terraform {
  backend "gcs" {
    bucket = "uzhorodosm"
    prefix = "state"
  }
}
