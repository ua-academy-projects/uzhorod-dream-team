locals {
  grants = {
    for pair in flatten([
      for service, settings in var.cfg.services : [
        for secret in settings.secrets : { service = service, secret = secret }
      ]
    ]) : "${pair.service}/${pair.secret}" => pair if contains(var.names, pair.secret)
  }
}

resource "google_secret_manager_secret_iam_member" "accessor" {
  for_each = local.grants

  project   = var.cfg.gcp.project_id
  secret_id = google_secret_manager_secret.secret[each.value.secret].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = var.principals[each.value.service]
}
