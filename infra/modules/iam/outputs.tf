output "emails" {
  value      = { for k, a in google_service_account.app : k => a.email }
  depends_on = [time_sleep.iam]
}

output "db_user_names" {
  value      = { for k in local.cloudsql_keys : k => trimsuffix(google_service_account.app[k].email, ".gserviceaccount.com") }
  depends_on = [time_sleep.iam]
}

output "grant_roles" {
  value = toset([for g in local.grants : g.role])
}
