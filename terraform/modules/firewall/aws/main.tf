resource "aws_security_group" "service" {
  for_each    = var.services
  name_prefix = "${var.name}-${each.key}-"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.name}-${each.key}" }
}
resource "aws_vpc_security_group_egress_rule" "outbound" {
  for_each          = var.services
  security_group_id = aws_security_group.service[each.key].id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
resource "aws_vpc_security_group_ingress_rule" "service" {
  for_each                     = var.rules
  security_group_id            = aws_security_group.service[each.value.target].id
  referenced_security_group_id = aws_security_group.service[each.value.source].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
}
locals {
  web_rules = { for pair in setproduct(var.web_cidrs, var.web_ports) : "${pair[0]}:${pair[1]}" => { cidr = pair[0], port = pair[1] } }
}
resource "aws_vpc_security_group_ingress_rule" "web" {
  for_each          = local.web_rules
  security_group_id = aws_security_group.service["ui"].id
  cidr_ipv4         = each.value.cidr
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
}
