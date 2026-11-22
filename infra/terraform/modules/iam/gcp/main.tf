locals {
  vms = {
    for name, vm in var.cfg.vm.instances : name => vm
    if coalesce(vm.provider, var.cfg.provider) == "gcp" && (vm.needs_registry || length(vm.secrets) > 0)
  }
}

resource "google_service_account" "vm" {
  for_each = local.vms

  account_id   = "${var.cfg.name_prefix}-${each.key}"
  display_name = "Kyiv Air ${title(each.key)}"
}
