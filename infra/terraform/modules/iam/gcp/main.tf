resource "google_service_account" "vm" {
  for_each = {
    for name, cfg in var.cfg.vm.instances : name => cfg
    if lookup(cfg, "provider", var.cfg.provider) == "gcp" &&
    (lookup(cfg, "needs_registry", false) || length(toset(lookup(cfg, "secrets", []))) > 0)
  }

  account_id   = "kyiv-air-${each.key}"
  display_name = "Kyiv Air ${title(each.key)}"
}
