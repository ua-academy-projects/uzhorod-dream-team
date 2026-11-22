locals {
  defaults     = var.cfg.vm.defaults
  aws_defaults = var.cfg.vm.defaults.aws
  vms = {
    for name, vm in var.cfg.vm.instances : name => {
      subnet     = coalesce(vm.subnet, local.aws_defaults.subnet, local.defaults.subnet)
      public_ip  = coalesce(vm.public_ip, local.aws_defaults.public_ip, local.defaults.public_ip)
      private_ip = vm.private_ip
      groups     = vm.groups
    } if coalesce(vm.provider, var.cfg.provider) == "aws"
  }
}

resource "aws_eip" "public" {
  for_each = { for name, vm in local.vms : name => vm if vm.public_ip == "static" }

  domain = "vpc"

  tags = {
    Name = "${var.cfg.name_prefix}-${each.key}"
  }
}

resource "aws_eip" "bastion" {
  domain            = "vpc"
  network_interface = aws_network_interface.bastion.id

  tags = {
    Name = "${var.cfg.name_prefix}-bastion"
  }

  depends_on = [aws_internet_gateway.main]
}
