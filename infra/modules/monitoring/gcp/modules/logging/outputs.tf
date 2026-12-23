output "metrics" {
  value = { for k, m in google_logging_metric.metric : k => { name = m.name, filter = m.filter } }
}

output "promql" {
  value = { for k, m in google_logging_metric.metric : k => "logging_googleapis_com:user_${m.name}" }
}
