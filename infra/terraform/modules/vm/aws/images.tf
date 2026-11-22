locals {
  canonical_owner = "099720109477"
  images          = toset(concat([for vm in values(var.vms) : vm.boot_disk.image], [var.bastion.boot_disk.image]))
}

data "aws_ami" "images" {
  for_each = local.images

  owners      = [local.canonical_owner]
  most_recent = true

  filter {
    name   = "name"
    values = [local.mappings.images[each.key]]
  }
}
