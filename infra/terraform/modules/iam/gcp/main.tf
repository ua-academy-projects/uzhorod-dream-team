resource "google_service_account" "vm" {
  for_each = var.vm_names

  account_id   = "${var.cfg.name_prefix}-${each.key}"
  display_name = "Kyiv Air ${title(each.key)}"
}
