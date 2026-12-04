locals {
  clouds       = ["gcp", "aws"]
  deploy_db_vm = !(var.cfg.modes.managed_sql && var.cfg.modes.postgres_only)

  sql_provider = var.cfg.modes.managed_sql ? coalesce(var.cfg.managed_sql.provider, var.cfg.provider) : null
  active_clouds = distinct(compact(concat(
    [var.cfg.provider, local.sql_provider],
    [for vm in values(var.cfg.vm.instances) : coalesce(vm.provider, var.cfg.provider)],
  )))

  vm_names = {
    for cloud in local.clouds : cloud => sort([
      for name, vm in var.cfg.vm.instances : name
      if coalesce(vm.provider, var.cfg.provider) == cloud && (name != "db" || local.deploy_db_vm)
    ])
  }
}
