resource "aws_route" "internet" {
  route_table_id         = aws_route_table.main.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

resource "aws_network_interface" "bastion" {
  subnet_id         = aws_subnet.subnets[local.bastion_subnet].id
  security_groups   = [aws_security_group.groups["bastion"].id]
  source_dest_check = false

  tags = {
    Name = "${var.cfg.name_prefix}-bastion"
  }
}

resource "aws_route" "remote" {
  for_each = var.remote_cidrs

  route_table_id         = aws_route_table.main.id
  destination_cidr_block = each.value
  network_interface_id   = aws_network_interface.bastion.id
}
