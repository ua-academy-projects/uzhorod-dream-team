locals {
  # Keep output keys configuration-derived even when instance IDs are unknown.
  # Monitoring uses those keys for for_each during the initial plan.
  gcp_instance_keys = var.gcp_config == null ? [] : [for key in keys(var.gcp_config.compute.instances) : key if key != "bastion"]
}
