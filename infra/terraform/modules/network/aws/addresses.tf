resource "aws_eip" "public" {
  for_each = { for name, vm in var.vms : name => vm if vm.public_ip == "static" }

  domain = "vpc"

  tags = {
    Name = "${var.cfg.name_prefix}-${each.key}"
  }
}
