output "dashboard_url" {
  description = "The cluster's dashboard in the cloud's console (null without one)"
  value       = one(module.gcp[*].dashboard_url)
}
