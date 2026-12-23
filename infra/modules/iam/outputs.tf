output "emails" {
  value      = { for k, a in google_service_account.app : k => a.email if k != "gcp-jump" }
  depends_on = [time_sleep.iam]
}

output "bastion_email" {
  value      = try(google_service_account.app["gcp-jump"].email, null)
  depends_on = [time_sleep.iam]
}

output "grant_roles" {
  value = toset([for g in local.grants : g.role])
}

output "tailscale_condition" {
  value = one(google_project_iam_member.tailscale[*].condition[0].expression)
}

output "gke_node_email" {
  value      = one(google_service_account.gke_nodes[*].email)
  depends_on = [time_sleep.iam]
}
