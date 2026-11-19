resource "google_project_iam_member" "ops_agent" {
  for_each = {
    for pair in setproduct(keys(var.identities), ["roles/monitoring.metricWriter", "roles/logging.logWriter"]) :
    "${pair[0]}-${pair[1]}" => { name = pair[0], role = pair[1] }
  }

  project = var.cfg.gcp.project_id
  role    = each.value.role
  member  = "serviceAccount:${var.identities[each.value.name].email}"
}
