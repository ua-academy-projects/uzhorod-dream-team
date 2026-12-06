locals {
  default_subnet = coalesce(var.cfg.vm.defaults.gcp.subnet, var.cfg.vm.defaults.subnet)

  load_balancers = {
    for name, lb in var.cfg.load_balancers : name => {
      scheme = upper(lb.scheme)
      ports  = sort([for port in lb.ports : tostring(port)])
      health = {
        protocol = lb.health_check.protocol
        port     = coalesce(lb.health_check.port, min(lb.ports...))
        path     = lb.health_check.path
      }
      groups  = sort(tolist(lb.target_groups))
      address = lb.private_ip
      subnet  = coalesce(lb.subnet, local.default_subnet)
      members = sort([for vm_name, vm in var.vms : vm_name if length(setintersection(vm.groups, lb.target_groups)) > 0])
    }
  }

  membership = {
    for vm_name in keys(var.vms) : vm_name => sort([
      for name, lb in local.load_balancers : name if contains(lb.members, vm_name)
    ])
  }
}

resource "google_compute_instance_group" "lb" {
  for_each = local.load_balancers

  project   = var.cfg.gcp.project_id
  name      = "${var.cfg.name_prefix}-${each.key}"
  zone      = local.zone
  instances = [for vm_name in each.value.members : var.vms[vm_name].self_link]

  lifecycle {
    precondition {
      condition     = length(each.value.members) > 0
      error_message = "Load balancer ${each.key} matches no VM: no VM has any of the groups ${join(", ", each.value.groups)}."
    }
    precondition {
      condition     = alltrue([for vm_name in each.value.members : length(local.membership[vm_name]) == 1])
      error_message = "A VM can back only one load balancer. Shared VMs: ${join(", ", [for vm_name in each.value.members : "${vm_name} (${join(", ", local.membership[vm_name])})" if length(local.membership[vm_name]) > 1])}."
    }
  }
}

resource "google_compute_region_health_check" "lb" {
  for_each = local.load_balancers

  project = var.cfg.gcp.project_id
  name    = "${var.cfg.name_prefix}-${each.key}"
  region  = local.region

  dynamic "tcp_health_check" {
    for_each = each.value.health.protocol == "tcp" ? [each.value.health] : []
    content {
      port = tcp_health_check.value.port
    }
  }

  dynamic "http_health_check" {
    for_each = each.value.health.protocol == "http" ? [each.value.health] : []
    content {
      port         = http_health_check.value.port
      request_path = http_health_check.value.path
    }
  }

  dynamic "https_health_check" {
    for_each = each.value.health.protocol == "https" ? [each.value.health] : []
    content {
      port         = https_health_check.value.port
      request_path = https_health_check.value.path
    }
  }
}

resource "google_compute_region_backend_service" "lb" {
  for_each = local.load_balancers

  project               = var.cfg.gcp.project_id
  name                  = "${var.cfg.name_prefix}-${each.key}"
  region                = local.region
  protocol              = "TCP"
  load_balancing_scheme = each.value.scheme
  network               = each.value.scheme == "INTERNAL" ? var.network.network_id : null
  health_checks         = [google_compute_region_health_check.lb[each.key].id]

  backend {
    group          = google_compute_instance_group.lb[each.key].self_link
    balancing_mode = "CONNECTION"
  }
}

resource "google_compute_address" "lb" {
  for_each = local.load_balancers

  project      = var.cfg.gcp.project_id
  name         = "${var.cfg.name_prefix}-${each.key}"
  region       = local.region
  address_type = each.value.scheme
  network_tier = each.value.scheme == "EXTERNAL" ? var.cfg.gcp.network_tier : null
  subnetwork   = each.value.scheme == "INTERNAL" ? var.network.subnet_ids[each.value.subnet] : null
  address      = each.value.address
}

resource "google_compute_forwarding_rule" "lb" {
  for_each = local.load_balancers

  project               = var.cfg.gcp.project_id
  name                  = "${var.cfg.name_prefix}-${each.key}"
  region                = local.region
  load_balancing_scheme = each.value.scheme
  backend_service       = google_compute_region_backend_service.lb[each.key].id
  ip_address            = google_compute_address.lb[each.key].address
  ip_protocol           = "TCP"
  ports                 = each.value.ports
  network_tier          = each.value.scheme == "EXTERNAL" ? var.cfg.gcp.network_tier : null
  network               = each.value.scheme == "INTERNAL" ? var.network.network_id : null
  subnetwork            = each.value.scheme == "INTERNAL" ? var.network.subnet_ids[each.value.subnet] : null
}
