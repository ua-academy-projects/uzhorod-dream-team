# Address changes; Terraform moves the state instead of recreating resources.
moved {
  from = module.compute.module.gcp[0].google_compute_instance.instances["bastion"]
  to   = module.compute.module.gcp[0].google_compute_instance.bastion[0]
}

# Application modules grouped by concern (each dispatches to its clouds).
moved {
  from = module.gcp_secrets[0]
  to   = module.secrets.module.gcp[0]
}

moved {
  from = module.gcp_registry[0]
  to   = module.registry.module.gcp[0]
}

moved {
  from = module.gcp_sql[0]
  to   = module.database.module.gcp[0]
}

moved {
  from = module.gcp_iap[0]
  to   = module.access.module.gcp[0]
}

moved {
  from = module.gcp_monitoring[0]
  to   = module.monitoring.module.gcp[0]
}

moved {
  from = module.aws_secrets[0]
  to   = module.secrets.module.aws[0]
}

moved {
  from = module.aws_registry[0]
  to   = module.registry.module.aws[0]
}

moved {
  from = module.aws_iam[0]
  to   = module.access.module.aws[0]
}

moved {
  from = module.aws_database[0]
  to   = module.database.module.aws[0]
}

moved {
  from = module.aws_monitoring[0]
  to   = module.monitoring.module.aws[0]
}

moved {
  from = module.gcp_kubernetes_nodes[0].google_artifact_registry_repository_iam_member.node_reader
  to   = module.gcp_kubernetes_nodes[0].google_artifact_registry_repository_iam_member.node_reader[0]
}
