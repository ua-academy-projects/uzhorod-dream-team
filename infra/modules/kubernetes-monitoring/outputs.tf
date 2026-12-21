output "alert_names" {
  description = "Names of the alerts created in the cluster's cloud."
  value       = concat(try(module.gcp[0].alert_names, []), try(module.azure[0].alert_names, []), try(module.aws[0].alert_names, []))
}
