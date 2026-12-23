locals {
  tailnet = "100.64.0.0/10"
  b       = var.bastion
  eks     = var.pod_cidr != null
  groups  = toset(concat(["bastion"], var.managed ? [] : ["node", "server"], local.eks ? ["eks-api"] : []))
  cidr_rules = merge(
    local.b != null && try(local.b.ssh, false) ? { for a in var.common.admin_cidrs : "bastion-ssh-${a}" => { group = "bastion", protocol = "tcp", from = var.common.ssh_port, to = var.common.ssh_port, cidr = a } } : {},
    local.b != null ? { bastion-tailscale = { group = "bastion", protocol = "udp", from = var.common.udp_port, to = var.common.udp_port, cidr = "0.0.0.0/0" } } : {},
    local.b != null ? { bastion-forward = { group = "bastion", protocol = "-1", from = null, to = null, cidr = var.subnet_cidr } } : {},
    local.b != null && local.eks ? { bastion-forward-pods = { group = "bastion", protocol = "-1", from = null, to = null, cidr = var.pod_cidr } } : {},
    local.eks ? { admin-api = { group = "eks-api", protocol = "tcp", from = 443, to = 443, cidr = local.tailnet } } : {},
    { for k, r in {
      admin-ssh = { group = "node", protocol = "tcp", from = 22, to = 22, cidr = local.tailnet }
      admin-api = { group = "server", protocol = "tcp", from = 6443, to = 6443, cidr = local.tailnet }
    } : k => r if !var.managed },
    merge([for p in var.managed ? [] : var.peer_cidrs : {
      "k3s-peer-kubelet-${p}" = { group = "node", protocol = "tcp", from = 10250, to = 10250, cidr = p }
      "k3s-peer-flannel-${p}" = { group = "node", protocol = "udp", from = 8472, to = 8472, cidr = p }
      "k3s-peer-api-${p}"     = { group = "server", protocol = "tcp", from = 6443, to = 6443, cidr = p }
      "k3s-peer-etcd-${p}"    = { group = "server", protocol = "tcp", from = 2379, to = 2380, cidr = p }
    }]...),
  )
  group_rules = merge(local.eks ? {
    admin-api-bastion = { group = "eks-api", protocol = "tcp", from = 443, to = 443, source = "bastion" }
    } : {}, { for k, r in {
      admin-ssh-bastion = { group = "node", protocol = "tcp", from = 22, to = 22, source = "bastion" }
      admin-api-bastion = { group = "server", protocol = "tcp", from = 6443, to = 6443, source = "bastion" }
      k3s-kubelet       = { group = "node", protocol = "tcp", from = 10250, to = 10250, source = "node" }
      k3s-flannel       = { group = "node", protocol = "udp", from = 8472, to = 8472, source = "node" }
      k3s-api           = { group = "server", protocol = "tcp", from = 6443, to = 6443, source = "node" }
      k3s-etcd          = { group = "server", protocol = "tcp", from = 2379, to = 2380, source = "server" }
  } : k => r if !var.managed })
}

resource "aws_security_group" "node" {
  for_each = local.groups

  name        = "${var.common.name_prefix}-${each.key}"
  description = "${var.common.name_prefix} ${each.key}"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.common.name_prefix}-${each.key}"
  }
}

resource "aws_vpc_security_group_egress_rule" "all" {
  for_each = aws_security_group.node

  security_group_id = each.value.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "cidr" {
  for_each = local.cidr_rules

  security_group_id = aws_security_group.node[each.value.group].id
  ip_protocol       = each.value.protocol
  from_port         = each.value.from
  to_port           = each.value.to
  cidr_ipv4         = each.value.cidr
}

resource "aws_vpc_security_group_ingress_rule" "group" {
  for_each = local.group_rules

  security_group_id            = aws_security_group.node[each.value.group].id
  ip_protocol                  = each.value.protocol
  from_port                    = each.value.from
  to_port                      = each.value.to
  referenced_security_group_id = aws_security_group.node[each.value.source].id
}
