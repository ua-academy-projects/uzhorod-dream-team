# secrets

Per-service application secrets. `gcp/`: Secret Manager secrets and one service account per service; `aws/`: Secrets Manager secrets. Each child runs only when its input (`gcp`, `aws`) is not null.
