locals {
  configuration  = jsondecode(file(startswith(var.config_file, "/") ? var.config_file : "${path.root}/${var.config_file}"))
  infrastructure = local.configuration
  application = {
    ports       = local.configuration.ports
    application = local.configuration.application
  }
  monitoring = jsondecode(file(startswith(var.monitoring_file, "/") ? var.monitoring_file : "${path.root}/${var.monitoring_file}")).monitoring

  placements = module.vm_config.placements

  instances = module.vm_config.instances

  gcp_instances = { for key, vm in local.instances : vm.resource_key => merge(vm, {
    name                   = try(vm.name, "${key}-instance")
    network_ip             = try(vm.network_ip, null)
    tags                   = try(vm.tags, ["${key}-service", "internal-service"])
    public_ip              = try(vm.public_ip, false)
    static_public_ip       = try(vm.static_public_ip, false)
    attach_service_account = try(local.placements[key].attach_service_account, try(local.infrastructure.clouds.gcp.compute.defaults.attach_service_account, true) && contains(keys(local.infrastructure.clouds.gcp.secret_manager.services), vm.resource_key) && local.gcp_application_resources)
    boot_disk              = merge(vm.boot_disk, { image = vm.image })
    startup                = try(vm.startup, { type = "none" })
  }) if vm.cloud == "gcp" }

  aws_instances = { for key, vm in local.instances : vm.resource_key => merge(vm, {
    ami            = vm.image
    instance_type  = vm.machine_type
    public         = try(vm.public_ip, false)
    disk_size      = vm.boot_disk.size_gb
    boot_disk_type = vm.boot_disk.type
    # The subnet is authoritative for EC2 placement; an explicit zone is checked below.
    zone = coalesce(try(vm.zone, null), try(merge(local.infrastructure.clouds.aws.network.public_subnets, local.infrastructure.clouds.aws.network.private_subnets)[vm.subnet].zone, null), "INVALID")
  }) if vm.cloud == "aws" }

  gcp_application_resources = try(local.infrastructure.clouds.gcp.application_resources, false)
  aws_application_resources = try(local.infrastructure.clouds.aws.application_resources, false)
  gcp_network_enabled       = length(local.gcp_instances) > 0 || local.gcp_application_resources || try(local.infrastructure.clouds.gcp.cloud_sql.managed, false)
  aws_network_enabled       = length(local.aws_instances) > 0 || try(local.infrastructure.clouds.aws.database.provider == "rds", false)

  gcp_config = merge(local.application, local.infrastructure.clouds.gcp, {
    compute = {
      filter_unused_postgres = false
      defaults = merge(local.infrastructure.clouds.gcp.compute.defaults, {
        boot_disk = merge(local.infrastructure.clouds.gcp.compute.defaults.boot_disk, { image = local.infrastructure.clouds.gcp.compute.defaults.image })
      })
      instances = local.gcp_instances
    }
    firewall = {
      rules = [for rule in local.infrastructure.clouds.gcp.firewall.rules : merge(rule, {
        target_tags = rule.name == "allow-bastion-ssh" && anytrue([for key, vm in local.gcp_instances : !contains(["bastion", "fetcher", "history", "postgres", "ui"], key)]) ? distinct(concat(try(rule.target_tags, []), ["internal-service"])) : try(rule.target_tags, [])
      })]
    }
  })
  aws_config   = merge(local.application, local.infrastructure.clouds.aws)
  aws_services = setunion(toset(keys(local.aws_instances)), local.aws_application_resources ? toset(try(local.infrastructure.clouds.aws.services, [])) : toset([]))

  database_target = local.aws_config.database.provider == "rds" ? "database" : "postgres"
  aws_rules = { for name, rule in merge({
    ui_history       = { source = "ui", target = "history", port = local.application.ports.history }
    history_fetcher  = { source = "history", target = "fetcher", port = local.application.ports.fetcher }
    fetcher_database = { source = "fetcher", target = local.database_target, port = local.application.ports.postgres }
    history_database = { source = "history", target = local.database_target, port = local.application.ports.postgres }
    }, local.application.application.app_backend == "hybrid" ? {
    fetcher_rabbitmq = { source = "fetcher", target = "postgres", port = local.application.ports.rabbitmq }
    history_rabbitmq = { source = "history", target = "postgres", port = local.application.ports.rabbitmq }
    ui_redis         = { source = "ui", target = "postgres", port = local.application.ports.redis }
  } : {}) : name => rule if contains(keys(local.aws_instances), rule.source) && contains(concat(keys(local.aws_instances), local.database_target == "database" ? ["database"] : []), rule.target) }
}
