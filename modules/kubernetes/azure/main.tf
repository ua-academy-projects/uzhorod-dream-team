# AKS: a private cluster, its nodes in the private subnet, the pods in an overlay. The API has a private endpoint in that subnet
# and a public name that resolves to it: from the tailnet through the bastion, as in the other clouds. The network, the rules,
# the way out, the address of the ingress and the identity come ready from the other modules.

locals {
  # the pool inside the cluster resource, AKS does not let it go; by name, not the first one: another pool must not replace it
  system_pool = "workers"
  system      = lookup(var.node_pools, local.system_pool, null)
  user_pools  = { for name, pool in var.node_pools : name => pool if name != local.system_pool }

  day_names = { mon = "Monday", tue = "Tuesday", wed = "Wednesday", thu = "Thursday", fri = "Friday", sat = "Saturday", sun = "Sunday" }
  daily     = try(length(var.maintenance_window.days) == 7, false)
  # the same window for the cluster and for the images of the nodes; one schedule of AKS is a day of the week or every day
  window = var.maintenance_window == null ? [] : [{
    frequency   = local.daily ? "Daily" : "Weekly"
    day_of_week = local.daily ? null : local.day_names[var.maintenance_window.days[0]]
    start_time  = var.maintenance_window.start_utc
    duration    = var.maintenance_window.duration_hours
  }]
}

resource "azurerm_kubernetes_cluster" "main" {
  name                = "${var.name}-azure"
  location            = var.region
  resource_group_name = var.resource_group_name
  dns_prefix          = var.name
  sku_tier            = "Free"
  tags                = { project = var.name }

  # "None": no private DNS zone, the public name is enough. A zone would need a DNS forwarder in the VNet for the tailnet
  private_cluster_enabled             = true
  private_cluster_public_fqdn_enabled = true
  private_dns_zone_id                 = "None"
  run_command_enabled                 = false # `az aks command invoke` would reach the API past the bastion

  oidc_issuer_enabled = true # Workload Identity Federation with GCP

  # config.json monitoring.cloud.container_metrics: Azure Monitor managed Prometheus (ama-metrics in kube-system). Where the
  # metrics go (workspace, data collection rule and its association) is modules/monitoring/azure. Changed in place
  dynamic "monitor_metrics" {
    for_each = var.container_metrics ? [true] : []

    content {}
  }

  # Entra ID only: no certificates or tokens in a kubeconfig. Who gets in: the roles on the resource group (modules/iam)
  local_account_disabled = true
  azure_active_directory_role_based_access_control {
    azure_rbac_enabled = true
    tenant_id          = var.identity.tenant_id # one of tenant_id, admin_group_object_ids is required
  }

  # kubernetes.managed.version = auto: AKS upgrades the control plane and the nodes by itself, in the window
  automatic_upgrade_channel = "stable"
  node_os_upgrade_channel   = "NodeImage"

  identity {
    type         = "UserAssigned"
    identity_ids = [var.identity.id]
  }

  # required since azurerm 5.0; Manual = only the pools of the config
  node_provisioning_profile {
    mode = "Manual"
  }

  default_node_pool {
    name                        = local.system_pool
    temporary_name_for_rotation = "rotation"
    vm_size                     = local.system.machine_type
    zones                       = local.system.zones
    node_count                  = length(local.system.zones) * local.system.nodes_per_zone
    os_disk_size_gb             = local.system.disk_size_gb
    vnet_subnet_id              = var.subnet_id

    node_network_profile {
      application_security_group_ids = var.node_asg_ids
    }

    security {
      secure_boot_enabled = var.secure_boot
      vtpm_enabled        = true
    }

    # the default of AKS, written down so that it is not a diff
    upgrade_settings {
      max_surge = "10%"
    }
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    outbound_type       = "userAssignedNATGateway" # the one of modules/routes, it is on the subnet
    pod_cidr            = var.pod_cidr
    service_cidr        = var.service_cidr
    dns_service_ip      = cidrhost(var.service_cidr, 10)
  }

  dynamic "maintenance_window_auto_upgrade" {
    for_each = local.window

    content {
      frequency   = maintenance_window_auto_upgrade.value.frequency
      interval    = 1
      day_of_week = maintenance_window_auto_upgrade.value.day_of_week
      start_time  = maintenance_window_auto_upgrade.value.start_time
      utc_offset  = "+00:00"
      duration    = maintenance_window_auto_upgrade.value.duration
    }
  }

  dynamic "maintenance_window_node_os" {
    for_each = local.window

    content {
      frequency   = maintenance_window_node_os.value.frequency
      interval    = 1
      day_of_week = maintenance_window_node_os.value.day_of_week
      start_time  = maintenance_window_node_os.value.start_time
      utc_offset  = "+00:00"
      duration    = maintenance_window_node_os.value.duration
    }
  }

  lifecycle {
    precondition {
      condition     = local.system != null
      error_message = "kubernetes.managed.node_pools: Azure needs a pool named ${local.system_pool}, it is the system pool of AKS."
    }

    precondition {
      condition     = var.maintenance_window == null || contains([1, 7], try(length(var.maintenance_window.days), 0))
      error_message = "kubernetes.managed.maintenance_window.days: AKS takes one day or all seven."
    }

    precondition {
      condition     = alltrue([for pool in values(var.node_pools) : try(!startswith(pool.machine_type, "Standard_B"), false)])
      error_message = "kubernetes.managed.node_pools.*.size: a key of providers.azure.sizes, not of the B series (AKS refuses it for the system pool)."
    }

    precondition {
      condition = alltrue([for pool in values(var.node_pools) : try(
        length(pool.zones) > 0 && alltrue([for zone in pool.zones : zone != null])
        && pool.nodes_per_zone >= 1 && floor(pool.nodes_per_zone) == pool.nodes_per_zone, false
      )])
      error_message = "kubernetes.managed.node_pools.*: zones are keys of providers.azure.zones, at least one; nodes_per_zone is a whole number from 1."
    }
  }
}

resource "azurerm_kubernetes_cluster_node_pool" "pool" {
  for_each = local.user_pools

  name                        = each.key
  kubernetes_cluster_id       = azurerm_kubernetes_cluster.main.id
  mode                        = "User"
  temporary_name_for_rotation = "rot${substr(md5(each.key), 0, 8)}"
  vm_size                     = each.value.machine_type
  zones                       = each.value.zones
  node_count                  = length(each.value.zones) * each.value.nodes_per_zone
  os_disk_size_gb             = each.value.disk_size_gb
  vnet_subnet_id              = var.subnet_id
  tags                        = { project = var.name }

  node_network_profile {
    application_security_group_ids = var.node_asg_ids
  }

  security {
    secure_boot_enabled = var.secure_boot
    vtpm_enabled        = true
  }

  upgrade_settings {
    max_surge = "10%"
  }
}

# deletion_protection: AKS has none of its own
resource "azurerm_management_lock" "cluster" {
  count = var.deletion_protection ? 1 : 0

  name       = "${var.name}-aks"
  scope      = azurerm_kubernetes_cluster.main.id
  lock_level = "CanNotDelete"
  notes      = "kubernetes.managed.deletion_protection in config.json"
}
