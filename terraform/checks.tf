resource "terraform_data" "configuration" {
  lifecycle {
    precondition {
      condition     = contains(["aws", "gcp"], local.infrastructure.defaults.cloud) && alltrue([for vm in values(local.placements) : contains(["aws", "gcp"], vm.cloud)])
      error_message = "defaults.cloud and every VM cloud must be aws or gcp."
    }
    precondition {
      condition     = var.expected_account_id == null || try(local.infrastructure.clouds.aws.account_id == var.expected_account_id, true)
      error_message = "clouds.aws.account_id must match expected_account_id when the AWS account guard is enabled."
    }
    precondition {
      condition = alltrue([for vm in values(local.infrastructure.instances) : length(setsubtract(toset(keys(vm)), toset([
        "cloud", "resource_key", "name", "image", "machine_type", "region", "zone", "subnet", "network_ip", "tags", "public_ip", "static_public_ip", "attach_service_account", "startup", "boot_disk", "data_disks"
      ]))) == 0])
      error_message = "Unknown VM setting. Use cloud, image, machine_type, region/zone, boot_disk, data_disks or the documented network/access settings."
    }
    precondition {
      condition     = alltrue([for vm in values(local.instances) : vm.region == try(local.infrastructure.clouds[vm.cloud].region, "INVALID")])
      error_message = "This root supports one region per cloud. Set clouds.<cloud>.region; additional AWS regions require explicit provider aliases. VM region overrides must match the configured cloud region."
    }
    precondition {
      condition     = alltrue([for vm in values(local.instances) : vm.image != "INVALID" && vm.machine_type != "INVALID"])
      error_message = "Set image and machine_type on each VM or in its cloud compute.defaults."
    }
    precondition {
      condition     = alltrue([for vm in values(local.instances) : can(regex("^[a-z][a-z0-9_-]*$", vm.resource_key))])
      error_message = "VM resource_key (or its instance key) must start with a lowercase letter and use letters, digits, underscores or hyphens."
    }
    precondition {
      condition = alltrue([for vm in values(local.aws_instances) : try(
        vm.zone == merge(local.aws_config.network.public_subnets, local.aws_config.network.private_subnets)[vm.subnet].zone && startswith(vm.zone, vm.region), false
      )])
      error_message = "Every AWS VM must select an existing subnet in its requested zone and provider region."
    }
    precondition {
      condition     = alltrue([for vm in values(local.aws_instances) : can(regex("^ami-[0-9a-f]{8,17}$", vm.ami))])
      error_message = "AWS image must be a regional AMI ID. Its availability/owner/architecture must be checked before apply."
    }
    precondition {
      condition     = alltrue([for vm in values(local.gcp_instances) : !vm.attach_service_account || (local.gcp_application_resources && contains(keys(local.infrastructure.clouds.gcp.secret_manager.services), vm.resource_key))])
      error_message = "A GCP VM requesting a service account must have a secret_manager.services entry and application_resources=true. Set attach_service_account=false for a standalone VM."
    }
    precondition {
      condition     = !try(local.infrastructure.clouds.gcp.cloud_sql.managed, false) || local.gcp_application_resources
      error_message = "Managed Cloud SQL uses retained application accounts; keep GCP application_resources=true."
    }
    precondition {
      condition     = !try(local.infrastructure.clouds.gcp.cloud_sql.managed, false) || !local.infrastructure.clouds.gcp.cloud_sql.public_ip
      error_message = "Managed Cloud SQL must remain private; public IP is not supported by this deployment."
    }
    precondition {
      condition     = local.aws_config.database.provider != "rds" || length(toset([for subnet in values(local.aws_config.network.private_subnets) : subnet.zone])) >= 2
      error_message = "RDS requires private subnets in at least two availability zones."
    }
    precondition {
      condition = alltrue([for vm in values(local.instances) :
        length(setsubtract(toset(keys(vm.boot_disk)), toset(["type", "size_gb"]))) == 0 &&
        alltrue([for disk in values(vm.data_disks) : length(setsubtract(toset(keys(disk)), toset(["type", "size_gb", "device_name"]))) == 0])
      ])
      error_message = "boot_disk supports type/size_gb; each named data disk supports type/size_gb and AWS device_name."
    }
  }
}
