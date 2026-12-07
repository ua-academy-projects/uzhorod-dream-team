output "pool_id" {
  value = google_iam_workload_identity_pool.this.workload_identity_pool_id
}

output "provider_name" {
  value = google_iam_workload_identity_pool_provider.k3s.name
}

output "emails" {
  value      = { for n, a in google_service_account.workload : n => a.email }
  depends_on = [time_sleep.iam]
}

output "db_user_names" {
  value      = { for n in ["history", "fetcher"] : n => trimsuffix(google_service_account.workload[n].email, ".gserviceaccount.com") }
  depends_on = [time_sleep.iam]
}

output "account_ids" {
  value = { for n in local.workloads : n => "${local.prefix}-wl-${n}" }
}

output "subjects" {
  value = local.subjects
}

output "attribute_condition" {
  value = local.condition
}

output "issuer_uri" {
  value = local.issuer
}

output "subject_mapping" {
  value = google_iam_workload_identity_pool_provider.k3s.attribute_mapping["google.subject"]
}

output "jwks_ignored" {
  value = true
}

output "project_roles" {
  value = { for n, roles in local.project_roles : n => toset(roles) }
}

output "secret_roles" {
  value = { for k, g in local.secret_roles : k => g.secrets }
}

output "secret_conditions" {
  value = local.secret_conditions
}
