locals {
  # Google health checks for passthrough load balancers come from these ranges.
  health_check_ranges = ["35.191.0.0/16", "130.211.0.0/22"]

  backends = {
    for name, lb in var.load_balancers : name => {
      for key, vm in var.instances : key => vm if contains(vm.groups, lb.backend_group)
    }
  }

  # Unmanaged instance groups are zonal: one group per load balancer and zone.
  instance_groups = merge([for name, members in local.backends : {
    for zone in distinct([for vm in values(members) : vm.zone]) : "${name}/${zone}" => {
      lb_name   = name
      zone      = zone
      instances = [for vm in values(members) : vm.self_link if vm.zone == zone]
    }
  }]...)
}

resource "google_compute_address" "frontend" {
  for_each = var.load_balancers

  name         = "${each.key}-ilb"
  project      = var.project_id
  region       = var.region
  subnetwork   = var.subnet_id
  address_type = "INTERNAL"
  address      = each.value.address

  lifecycle {
    precondition {
      condition     = length(local.backends[each.key]) > 0
      error_message = "Load balancer ${each.key} has no VMs in group ${each.value.backend_group}."
    }
    precondition {
      condition     = !contains([for vm in values(var.instances) : vm.network_ip], each.value.address)
      error_message = "Load balancer ${each.key} address ${each.value.address} is already assigned to a VM."
    }
  }
}

resource "google_compute_instance_group" "backends" {
  for_each = local.instance_groups

  name      = "${each.value.lb_name}-${each.value.zone}"
  project   = var.project_id
  zone      = each.value.zone
  network   = var.network_id
  instances = each.value.instances
}

resource "google_compute_region_health_check" "tcp" {
  for_each = var.load_balancers

  name               = "${each.key}-tcp"
  project            = var.project_id
  region             = var.region
  check_interval_sec = 5
  timeout_sec        = 5

  tcp_health_check {
    port = each.value.port
  }
}

resource "google_compute_region_backend_service" "tcp" {
  for_each = var.load_balancers

  name                  = each.key
  project               = var.project_id
  region                = var.region
  protocol              = "TCP"
  load_balancing_scheme = "INTERNAL"
  health_checks         = [google_compute_region_health_check.tcp[each.key].id]

  dynamic "backend" {
    for_each = { for key, group in local.instance_groups : key => group if group.lb_name == each.key }
    content {
      group          = google_compute_instance_group.backends[backend.key].id
      balancing_mode = "CONNECTION"
    }
  }
}

resource "google_compute_forwarding_rule" "tcp" {
  for_each = var.load_balancers

  name                  = each.key
  project               = var.project_id
  region                = var.region
  load_balancing_scheme = "INTERNAL"
  ip_protocol           = "TCP"
  ip_address            = google_compute_address.frontend[each.key].address
  ports                 = [tostring(each.value.port)]
  network               = var.network_id
  subnetwork            = var.subnet_id
  backend_service       = google_compute_region_backend_service.tcp[each.key].id
}

# Passthrough load balancing keeps client source IPs, so the regular firewall
# rules still decide which clients may connect; only health probes need this.
resource "google_compute_firewall" "health_checks" {
  for_each = var.load_balancers

  name          = "allow-${each.key}-health-checks"
  project       = var.project_id
  network       = var.network_id
  direction     = "INGRESS"
  source_ranges = local.health_check_ranges
  target_tags   = [each.value.target_tag]

  allow {
    protocol = "tcp"
    ports    = [tostring(each.value.port)]
  }
}
