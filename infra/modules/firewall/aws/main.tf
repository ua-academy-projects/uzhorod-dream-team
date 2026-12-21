locals {
  name = var.config.prefix
  tags = { app = var.config.prefix, managed-by = "terraform" }

  vm_cidrs = concat([var.subnet_cidr], var.peer_cidrs)
}

resource "aws_security_group" "bastion" {
  name        = "${local.name}-bastion"
  description = "Bastion: SSH from you, and the traffic of the private subnet it forwards (NAT)"
  vpc_id      = var.network_id
  tags        = merge(local.tags, { Name = "${local.name}-bastion" })
}

resource "aws_vpc_security_group_ingress_rule" "ssh_to_bastion" {
  for_each          = toset(var.ssh_allowed_cidrs)
  security_group_id = aws_security_group.bastion.id
  cidr_ipv4         = each.key
  ip_protocol       = "tcp"
  from_port         = var.config.ssh.bastion_port
  to_port           = var.config.ssh.bastion_port
}

resource "aws_vpc_security_group_ingress_rule" "nat_from_private" {
  security_group_id = aws_security_group.bastion.id
  cidr_ipv4         = var.subnet_cidr
  ip_protocol       = "-1"
}

resource "aws_security_group" "vm" {
  name        = "${local.name}-vm"
  description = "Every VM but the bastion: SSH from the bastion, service ports from the VMs"
  vpc_id      = var.network_id
  tags        = merge(local.tags, { Name = "${local.name}-vm" })
}

resource "aws_vpc_security_group_ingress_rule" "ssh_from_bastion" {
  security_group_id            = aws_security_group.vm.id
  referenced_security_group_id = aws_security_group.bastion.id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

resource "aws_vpc_security_group_ingress_rule" "internal" {
  for_each          = { for pair in setproduct(local.vm_cidrs, var.internal_ports) : "${pair[0]}/${pair[1]}" => { cidr = pair[0], port = pair[1] } }
  security_group_id = aws_security_group.vm.id
  cidr_ipv4         = each.value.cidr
  ip_protocol       = "tcp"
  from_port         = tonumber(each.value.port)
  to_port           = tonumber(each.value.port)
}

resource "aws_vpc_security_group_ingress_rule" "icmp" {
  for_each          = toset(local.vm_cidrs)
  security_group_id = aws_security_group.vm.id
  cidr_ipv4         = each.key
  ip_protocol       = "icmp"
  from_port         = -1
  to_port           = -1
}

resource "aws_vpc_security_group_egress_rule" "all" {
  for_each          = { bastion = aws_security_group.bastion.id, vm = aws_security_group.vm.id }
  security_group_id = each.value
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_security_group" "k3s" {
  count       = var.k3s ? 1 : 0
  name        = "${local.name}-k3s"
  description = "The k3s nodes: the API (also from its load balancer), etcd, kubelet and flannel between them"
  vpc_id      = var.network_id
  tags        = merge(local.tags, { Name = "${local.name}-k3s" })
}

resource "aws_vpc_security_group_ingress_rule" "k3s" {
  for_each          = var.k3s ? { api = [6443, 6443], etcd = [2379, 2380], kubelet = [10250, 10250] } : {}
  security_group_id = aws_security_group.k3s[0].id
  cidr_ipv4         = var.subnet_cidr
  ip_protocol       = "tcp"
  from_port         = each.value[0]
  to_port           = each.value[1]
}

resource "aws_vpc_security_group_ingress_rule" "k3s_flannel" {
  count             = var.k3s ? 1 : 0
  security_group_id = aws_security_group.k3s[0].id
  cidr_ipv4         = var.subnet_cidr
  ip_protocol       = "udp"
  from_port         = 8472
  to_port           = 8472
}
