resource "google_secret_manager_secret_version" "secret" {
  for_each = var.names

  secret                 = google_secret_manager_secret.secret[each.value].id
  secret_data_wo         = lookup(var.payloads, each.value, "change_me")
  secret_data_wo_version = lookup(var.revisions, each.value, 1)

  lifecycle {
    create_before_destroy = true
  }
}
