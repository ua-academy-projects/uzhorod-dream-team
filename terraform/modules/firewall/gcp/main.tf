locals {
  config      = var.config.firewall
  ports       = merge(var.config.ports, { bastion_ssh = try(var.config.compute.instances.bastion.startup.ssh_port, var.config.ports.ssh) })
  active_tags = toset(flatten([for vm in values(var.config.compute.instances) : vm.tags]))
  rules = [for rule in local.config.rules : merge(rule, {
    source_tags = [for tag in rule.source_tags : tag if contains(local.active_tags, tag)]
    target_tags = [for tag in rule.target_tags : tag if contains(local.active_tags, tag)]
    enabled = (rule.enabled &&
      (length(rule.target_tags) == 0 || length(setintersection(toset(rule.target_tags), local.active_tags)) > 0) &&
      (length(rule.source_tags) == 0 || length(rule.source_ranges) > 0 || length(setintersection(toset(rule.source_tags), local.active_tags)) > 0) && (
        rule.requires == "self_managed_database" ? var.config.database.provider == "container" :
        rule.requires == "hybrid_backend" ? var.config.application.app_backend == "hybrid" : true
    ))
  })]
}

resource "google_compute_firewall" "rules" {
  for_each  = { for rule in local.rules : rule.name => rule if rule.enabled }
  name      = each.value.name
  network   = var.network_id
  direction = each.value.direction
  priority  = each.value.priority

  source_ranges      = each.value.source_ranges
  destination_ranges = each.value.destination_ranges
  source_tags        = length(each.value.source_tags) > 0 ? each.value.source_tags : null
  target_tags        = each.value.target_tags

  dynamic "allow" {
    for_each = each.value.allowed
    content {
      protocol = allow.value.protocol
      ports    = concat(allow.value.ports, [for key in allow.value.port_keys : tostring(local.ports[key])])
    }
  }
  dynamic "deny" {
    for_each = each.value.denied
    content {
      protocol = deny.value.protocol
      ports    = deny.value.ports
    }
  }
}

locals {
  peer_target_tags = distinct(flatten([
    for key, vm in var.config.compute.instances : vm.tags if key != "bastion"
  ]))
}

resource "google_compute_firewall" "intercloud" {
  count         = length(var.peer_cidrs) > 0 && length(var.peer_ports) > 0 && length(local.peer_target_tags) > 0 ? 1 : 0
  name          = "${var.config.network.name}-intercloud-ingress"
  network       = var.network_id
  direction     = "INGRESS"
  source_ranges = var.peer_cidrs
  target_tags   = local.peer_target_tags

  allow {
    protocol = "tcp"
    ports    = [for port in var.peer_ports : tostring(port)]
  }
}

