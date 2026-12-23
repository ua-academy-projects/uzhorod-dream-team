output "dashboard_url" {
  value = module.dashboard.dashboard_url
}

output "dashboard_json" {
  value = module.dashboard.dashboard_json
}

output "policies" {
  value = module.alerts.policies
}

output "channels" {
  value = module.alerts.channels
}

output "metrics" {
  value = try(module.logging[0].metrics, {})
}
