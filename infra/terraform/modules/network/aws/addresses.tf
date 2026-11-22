resource "aws_eip" "public" {
  for_each = { for name, vm in var.vms : name => vm if vm.public_ip == "static" }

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
