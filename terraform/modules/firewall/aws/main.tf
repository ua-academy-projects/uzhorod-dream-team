resource "aws_security_group" "service" {
  for_each    = var.services
  name_prefix = "${var.name}-${each.key}-"
  vpc_id      = var.vpc_id
  egress      = []
  tags        = { Name = "${var.name}-${each.key}" }

  # Egress is managed by aws_vpc_security_group_egress_rule resources below.
  lifecycle { ignore_changes = [egress] }
}
resource "aws_vpc_security_group_egress_rule" "internal" {
  for_each          = var.services
  security_group_id = aws_security_group.service[each.key].id
  cidr_ipv4         = var.vpc_cidr
  ip_protocol       = "-1"
}
locals {
  internet_egress = {
    for pair in setproduct(var.services, toset([80, 443])) :
    "${pair[0]}:${pair[1]}" => { service = pair[0], port = pair[1] }
  }
}
resource "aws_vpc_security_group_egress_rule" "internet_web" {
  for_each          = local.internet_egress
  security_group_id = aws_security_group.service[each.value.service].id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
}
resource "aws_vpc_security_group_ingress_rule" "service" {
  for_each                     = var.rules
  security_group_id            = aws_security_group.service[each.value.target].id
  referenced_security_group_id = aws_security_group.service[each.value.source].id
  ip_protocol                  = each.value.protocol
  from_port                    = each.value.port
  to_port                      = each.value.port
}
locals {
  web_rules = { for pair in setproduct(var.web_groups, var.web_cidrs, var.web_ports) : (pair[0] == "ui" ? "${pair[1]}:${pair[2]}" : "${pair[0]}:${pair[1]}:${pair[2]}") => { group = pair[0], cidr = pair[1], port = pair[2] } }
}
resource "aws_vpc_security_group_ingress_rule" "web" {
  for_each          = local.web_rules
  security_group_id = aws_security_group.service[each.value.group].id
  cidr_ipv4         = each.value.cidr
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
}

resource "aws_vpc_security_group_ingress_rule" "intercloud" {
  for_each = var.peer_cidr == null ? {} : {
    for pair in setproduct(var.services, var.intercloud_ports) : "${pair[0]}:${pair[1]}" => {
      service = pair[0]
      port    = pair[1]
    }
  }

  security_group_id = aws_security_group.service[each.value.service].id
  cidr_ipv4         = var.peer_cidr
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
}

resource "aws_vpc_security_group_egress_rule" "intercloud" {
  for_each = var.peer_cidr == null ? {} : {
    for pair in setproduct(var.services, var.intercloud_ports) : "${pair[0]}:${pair[1]}" => {
      service = pair[0]
      port    = pair[1]
    }
  }

  security_group_id = aws_security_group.service[each.value.service].id
  cidr_ipv4         = var.peer_cidr
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
}

resource "aws_security_group" "bastion" {
  count       = var.bastion_enabled ? 1 : 0
  name_prefix = "${var.name}-bastion-"
  description = "Intercloud subnet router bastion"
  vpc_id      = var.vpc_id
  egress      = []

  dynamic "ingress" {
    for_each = compact([var.vpc_cidr, var.peer_cidr])
    content {
      protocol    = "-1"
      from_port   = 0
      to_port     = 0
      cidr_blocks = [ingress.value]
    }
  }
  tags = { Name = "${var.name}-bastion" }

  # Egress is managed by aws_vpc_security_group_egress_rule.bastion.
  lifecycle { ignore_changes = [egress] }
}

resource "aws_vpc_security_group_egress_rule" "bastion" {
  count             = var.bastion_enabled ? 1 : 0
  security_group_id = aws_security_group.bastion[0].id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

output "bastion_id" {
  value = try(aws_security_group.bastion[0].id, null)
}
