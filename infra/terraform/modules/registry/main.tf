module "gcp" {
  source = "./gcp"
  count  = var.cfg.provider == "gcp" ? 1 : 0

  cfg     = var.cfg
  readers = var.readers.gcp
  writers = var.writers
}
