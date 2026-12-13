resource "terraform_data" "configuration" {
  lifecycle {
    precondition {
      condition     = alltrue([for vm in values(local.configuration.instances) : !can(vm.profile) || contains(keys(try(local.configuration.profiles, {})), try(vm.profile, ""))])
      error_message = "Every instance profile must name an entry in the top-level profiles map."
    }
    precondition {
      condition     = contains(["aws", "gcp", "azure"], local.infrastructure.defaults.cloud) && alltrue([for vm in values(local.placements) : contains(["aws", "gcp", "azure"], vm.cloud)])
      error_message = "defaults.cloud and every VM cloud must be aws, gcp or azure."
    }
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
      condition     = length(local.azure_instances) == 0 || local.azure_config != null
      error_message = "A VM with cloud = azure needs clouds.azure."
    }
    precondition {
      condition = length(local.azure_instances) == 0 || alltrue([for vm in concat(values(local.azure_instances), [module.vm_config.azure_bastion]) :
      vm.machine_type != "INVALID" && vm.image != "INVALID" && vm.network_ip != "INVALID" && vm.boot_disk.type != "INVALID"])
      error_message = "Every Azure VM and the Azure bastion need size, os, disk type and ip_index known to clouds.azure.compute and its VM subnet."
    }
    precondition {
      condition     = length(module.vm_config.azure_fixed_ips) == length(distinct(module.vm_config.azure_fixed_ips))
      error_message = "Two Azure VMs (or a VM and the bastion) share one private address."
    }
    precondition {
      condition     = var.expected_account_id == null || try(local.infrastructure.clouds.aws.account_id == var.expected_account_id, true)
      error_message = "clouds.aws.account_id must match expected_account_id when the AWS account guard is enabled."
    }
    precondition {
      condition     = alltrue([for key, vm in module.vm_config.instances : (length(try(vm.permissions, [])) == 0 && length(try(vm.secrets, [])) == 0) || contains(local.k3s_node_keys, vm.resource_key)])
      error_message = "permissions and secrets on a VM apply to the shared Kubernetes node identity; a service VM takes them from services.<name>."
    }
    precondition {
      condition     = alltrue([for service in module.vm_config.k3s_node_access.secrets : contains(keys(local.services), service)])
      error_message = "Kubernetes node secrets must name services from the top-level services map."
    }
    precondition {
      condition = alltrue([for vm in values(local.infrastructure.instances) : length(setsubtract(toset(keys(vm)), toset([
        "cloud", "resource_key", "role", "name", "size", "os", "region", "zone", "subnet", "ip_index", "groups", "permissions", "secrets", "public_ip", "static_public_ip", "attach_service_account", "startup", "boot_disk", "data_disks"
      ]))) == 0])
      error_message = "Unknown VM setting. Use role, cloud, size, os, ip_index, region/zone, boot_disk, data_disks or the documented network/access settings."
    }
    precondition {
      condition = alltrue([for vm in values(local.infrastructure.instances) : alltrue([
        for group in try(vm.groups, []) : can(regex("^[a-z][a-z0-9_]*$", group)) && !contains(concat(["all", "ungrouped", "internal", "bastion", "os_ubuntu", "os_debian", "cloud_gcp", "cloud_aws"], keys(local.services)), group)
      ])])
      error_message = "Custom VM groups must be lowercase Ansible group names and cannot duplicate built-in service groups."
    }
    precondition {
      condition = alltrue([for vm in values(local.infrastructure.instances) : alltrue([
        for group in [vm.role] : can(regex("^[a-z][a-z0-9-]*$", group))
      ])])
      error_message = "role must be a lowercase network identifier containing letters, digits and hyphens."
    }
    precondition {
      condition     = alltrue([for vm in values(local.instances) : vm.region == try(local.infrastructure.clouds[vm.cloud].region, "INVALID")])
      error_message = "This root supports one region per cloud. Set clouds.<cloud>.region; additional AWS regions require explicit provider aliases. VM region overrides must match the configured cloud region."
    }
    precondition {
      condition     = alltrue([for vm in values(local.instances) : vm.image != "INVALID" && vm.machine_type != "INVALID"])
      error_message = "Every VM size and os must be a key of clouds.<cloud>.compute.sizes / images (set them on the VM or in compute.defaults)."
    }
    precondition {
      condition = alltrue([for vm in values(local.instances) :
        vm.boot_disk.type != "INVALID" && alltrue([for disk in values(vm.data_disks) : disk.type != "INVALID"])
      ])
      error_message = "Every disk type must be a key of clouds.<cloud>.compute.disk_types (for example standard or ssd)."
    }
    precondition {
      condition     = alltrue([for vm in values(local.instances) : vm.network_ip != "INVALID"]) && !contains(values(local.gcp_load_balancers)[*].address, "INVALID") && !contains([for vm in values(local.gcp_bastion) : vm.network_ip], "INVALID")
      error_message = "Every ip_index (VMs, clouds.gcp.compute.bastion, internal load balancers) must fit inside its subnet."
    }
    precondition {
      condition     = alltrue([for cloud, ips in module.vm_config.fixed_ips : length(ips) == length(distinct(ips))])
      error_message = "Two VMs, bastions or load balancers resolve to the same private address: every ip_index must be unique per cloud."
    }
    precondition {
      condition     = length(local.k3s_server_clouds) <= 1
      error_message = "All K3s nodes must be in one cloud."
    }
    precondition {
      condition     = local.k3s_server_count == 0 || local.k3s_server_count % 2 == 1
      error_message = "K3s needs an odd number of control-plane servers (1, 3, 5) for an etcd quorum."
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
      condition     = alltrue([for vm in values(local.aws_instances) : contains(keys(local.aws_config.compute.images), vm.image)])
      error_message = "AWS VM image must reference a key in clouds.aws.compute.images."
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
    precondition {
      condition = alltrue([for vm in values(local.instances) :
        length(setsubtract(toset(keys(vm.boot_disk)), toset(["type", "size_gb"]))) == 0 &&
        alltrue([for disk in values(vm.data_disks) : length(setsubtract(toset(keys(disk)), toset(["type", "size_gb", "device_name"]))) == 0])
      ])
      error_message = "boot_disk supports type/size_gb; each named data disk supports type/size_gb and AWS device_name."
    }
  }
}
