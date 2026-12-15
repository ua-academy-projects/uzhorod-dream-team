# Secret Manager: the secrets and, for those that have a value, its first version.
# The replica is in the region of the project (user managed), not spread over the world.

resource "google_secret_manager_secret" "secret" {
  for_each = toset(var.names)

  project   = var.project_id
  secret_id = each.key
  labels    = { project = var.name }

  replication {
    user_managed {
      replicas {
        location = var.region
      }
    }
  }
}

# A new value is a new version; the old one is destroyed
resource "google_secret_manager_secret_version" "value" {
  for_each = nonsensitive(toset(keys(var.values)))

  secret      = google_secret_manager_secret.secret[each.key].id
  secret_data = var.values[each.key]

  lifecycle {
    precondition {
      condition     = contains(var.names, each.key)
      error_message = "A value is given for secret ${each.key}, which is not in config.json secrets."
    }
  }
}
