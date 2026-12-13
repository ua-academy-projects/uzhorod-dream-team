locals {
  config      = var.config.firewall
  ports       = var.config.ports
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

  peer_target_tags = distinct(flatten([
    for key, vm in var.config.compute.instances : vm.tags if key != "bastion"
  ]))
}
