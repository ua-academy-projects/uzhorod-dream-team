locals {
  vm_groups      = sort(distinct(flatten([for vm in values(local.vms) : tolist(vm.groups)])))
  sg_groups      = concat(local.vm_groups, ["bastion"])
  bastion_subnet = coalesce(var.cfg.bastion.subnet, local.aws_defaults.subnet, local.defaults.subnet)

  firewall_rules = {
    for name, rule in var.cfg.network.firewall_rules : name => {
      target_groups = sort([for group in rule.target_groups : group if contains(local.sg_groups, group)])
      ports         = sort([for port in rule.ports : tostring(port)])
      source_ranges = sort(distinct(concat(
        tolist(rule.source_ranges),
        flatten([for group in rule.source_groups : lookup(var.group_ranges, group, [])]),
      )))
    }
  }

  aws_firewall_rules = { for name, rule in local.firewall_rules : name => rule if length(rule.target_groups) > 0 }

  ingress_rules = merge([
    for name, rule in local.aws_firewall_rules : {
      for pair in setproduct(rule.target_groups, rule.ports) : "${name}-${pair[0]}-${pair[1]}" => {
        rule  = name
        group = pair[0]
        port  = tonumber(pair[1])
      }
    }
  ]...)
}

resource "aws_security_group" "groups" {
  for_each = toset(local.sg_groups)

  name        = "${var.cfg.name_prefix}-${each.key}"
  description = "Kyiv Air ${each.key}"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.cfg.name_prefix}-${each.key}"
  }
}

resource "aws_vpc_security_group_egress_rule" "all" {
  for_each = aws_security_group.groups

  security_group_id = each.value.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_ec2_managed_prefix_list" "ingress" {
  for_each = local.aws_firewall_rules

  name           = "${var.cfg.name_prefix}-${each.key}"
  address_family = "IPv4"
  max_entries    = length(each.value.source_ranges)

  dynamic "entry" {
    for_each = each.value.source_ranges
    content {
      cidr = entry.value
    }
  }

  lifecycle {
    precondition {
      condition     = length(each.value.source_ranges) > 0
      error_message = "Firewall rule ${each.key} resolves to no source ranges."
    }
  }

  tags = {
    Name = "${var.cfg.name_prefix}-${each.key}"
  }
}

resource "aws_vpc_security_group_ingress_rule" "ingress" {
  for_each = local.ingress_rules

  security_group_id = aws_security_group.groups[each.value.group].id
  prefix_list_id    = aws_ec2_managed_prefix_list.ingress[each.value.rule].id
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
}

resource "aws_vpc_security_group_ingress_rule" "ssh_bastion" {
  for_each = toset(local.vm_groups)

  security_group_id            = aws_security_group.groups[each.key].id
  referenced_security_group_id = aws_security_group.groups["bastion"].id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

resource "aws_vpc_security_group_ingress_rule" "ssh_ec2_connect" {
  security_group_id            = aws_security_group.groups["bastion"].id
  referenced_security_group_id = aws_security_group.ec2_connect.id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

resource "aws_vpc_security_group_ingress_rule" "tailscale_direct" {
  security_group_id = aws_security_group.groups["bastion"].id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "udp"
  from_port         = 41641
  to_port           = 41641
}

resource "aws_vpc_security_group_ingress_rule" "bastion_forward" {
  for_each = var.cfg.network.subnets.aws

  security_group_id = aws_security_group.groups["bastion"].id
  cidr_ipv4         = each.value.cidr
  ip_protocol       = "-1"
}

resource "aws_security_group" "ec2_connect" {
  name        = "${var.cfg.name_prefix}-ec2-connect"
  description = "Kyiv Air EC2 Instance Connect endpoint"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.cfg.name_prefix}-ec2-connect"
  }
}

resource "aws_vpc_security_group_egress_rule" "ec2_connect_ssh" {
  security_group_id            = aws_security_group.ec2_connect.id
  referenced_security_group_id = aws_security_group.groups["bastion"].id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

resource "aws_ec2_instance_connect_endpoint" "main" {
  subnet_id          = aws_subnet.subnets[local.bastion_subnet].id
  security_group_ids = [aws_security_group.ec2_connect.id]
  preserve_client_ip = false

  tags = {
    Name = "${var.cfg.name_prefix}-ec2-connect"
  }
}
