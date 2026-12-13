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
