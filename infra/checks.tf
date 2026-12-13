# Plan-time checks only Terraform can make (resolved values, the AWS account guard,
# cloud-specific rules). Everything the configuration alone decides is checked
# earlier by config.schema.json and scripts/validate_config.py (make runs it first).
resource "terraform_data" "configuration" {
  lifecycle {
    precondition {
      condition     = !local.intercloud_enabled || local.gcp_cidr_start > local.aws_cidr_end || local.aws_cidr_start > local.gcp_cidr_end
      error_message = "AWS and GCP CIDR ranges must not overlap before private intercloud routing can be enabled."
    }
    precondition {
      condition = !local.intercloud_enabled || alltrue([
        for key in local.infrastructure.intercloud.allowed_ports : contains(keys(local.application.ports), key)
      ])
      error_message = "intercloud.allowed_ports must reference keys from the shared ports map."
    }
    precondition {
      condition     = var.expected_account_id == null || try(local.infrastructure.clouds.aws.account_id == var.expected_account_id, true)
      error_message = "clouds.aws.account_id must match expected_account_id when the AWS account guard is enabled."
    }
    precondition {
      condition     = alltrue([for vm in values(local.instances) : vm.region == try(local.infrastructure.clouds[vm.cloud].region, "INVALID")])
      error_message = "This root supports one region per cloud. Set clouds.<cloud>.region; additional AWS regions require explicit provider aliases. VM region overrides must match the configured cloud region."
    }
    precondition {
      condition = alltrue([for vm in values(local.aws_instances) : try(
        vm.zone == merge(local.aws_config.network.public_subnets, local.aws_config.network.private_subnets)[vm.subnet].zone && startswith(vm.zone, vm.region), false
      )])
      error_message = "Every AWS VM must select an existing subnet in its requested zone and provider region."
    }
    precondition {
      condition = length(local.aws_instances) == 0 || (
        contains(keys(local.aws_config.compute.images), local.aws_config.compute.bastion.image) &&
        contains(keys(local.aws_config.network.private_subnets), local.aws_config.compute.bastion.subnet)
      )
      error_message = "AWS bastion image must reference clouds.aws.compute.images and its subnet must be private."
    }
    precondition {
      condition     = alltrue([for vm in values(local.gcp_instances) : !vm.attach_service_account || (local.gcp_application_resources && (contains(keys(local.gcp_secret_services), vm.resource_key) || contains(local.k3s_node_keys, vm.resource_key)))])
      error_message = "A GCP VM requesting a service account must be in the top-level services map (or be a K3s node from clouds.gcp.kubernetes.node_groups) and application_resources=true. Set attach_service_account=false for a standalone VM."
    }
    precondition {
      condition     = !try(local.infrastructure.clouds.gcp.cloud_sql.managed, false) || local.gcp_application_resources
      error_message = "Managed Cloud SQL uses retained application accounts; keep GCP application_resources=true."
    }
    precondition {
      condition     = !try(local.infrastructure.clouds.gcp.cloud_sql.managed, false) || !try(local.infrastructure.clouds.gcp.cloud_sql.public_ip, false)
      error_message = "Managed Cloud SQL must remain private; public IP is not supported by this deployment."
    }
    precondition {
      condition     = local.aws_config.database.provider != "rds" || length(toset([for subnet in values(local.aws_config.network.private_subnets) : subnet.zone])) >= 2
      error_message = "RDS requires private subnets in at least two availability zones."
    }
  }
}
