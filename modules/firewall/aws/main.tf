# Security groups play the part of the GCP network tags: one group per tag, a VM gets the groups of its tags.
#   bastion: ssh from bastion_from, Tailscale
#   node:    from the bastion (ssh, API), the cluster to itself, the load balancers from the VPC
#   ingress: the clients of the external load balancer (it keeps their address)
#   <name>-api (EKS): on the control plane, the API from the bastion (and the tailnet: the bastion source-NATs it)
# A managed cluster (EKS here, or one in another cloud) gets no rules of k3s nodes: EKS opens the control plane to its nodes
# itself (cluster security group), the AWS Load Balancer Controller opens the pods to its NLB. The node group stays: the
# nodes of EKS reach the database and the bastion with it.
# Ports in config.json are "N" or "N-M".

locals {
  port_range = { for p in distinct(concat(var.bastion_ports, var.cluster_tcp_ports, var.cluster_udp_ports, var.lb_ports, var.health_check_ports, var.ingress_ports)) : p => {
    from = tonumber(split("-", p)[0])
    to   = tonumber(reverse(split("-", p))[0])
  } }

  # "<rule>/<protocol>/<port>" => { group, protocol, port, cidr | group as the source }
  node_rules = merge(
    { for p in var.bastion_ports : "bastion/tcp/${p}" => { protocol = "tcp", port = p, cidr = null, source = aws_security_group.role[var.bastion_tag].id } },
    { for p in var.cluster_tcp_ports : "cluster/tcp/${p}" => { protocol = "tcp", port = p, cidr = null, source = aws_security_group.role[var.node_tag].id } },
    { for p in var.cluster_udp_ports : "cluster/udp/${p}" => { protocol = "udp", port = p, cidr = null, source = aws_security_group.role[var.node_tag].id } },
    # the internal balancer does not keep the client address, health checks come from its nodes: both are in the VPC
    { for p in distinct(concat(var.lb_ports, var.health_check_ports)) : "vpc/tcp/${p}" => { protocol = "tcp", port = p, cidr = var.vpc_cidr, source = null } },
  )

  ingress_rules = {
    for pair in setproduct(var.ingress_ports, var.ingress_source_ranges) : "${pair[0]}/${pair[1]}" => { port = pair[0], cidr = pair[1] }
  }
}

resource "aws_security_group" "role" {
  for_each = toset(var.managed ? [var.bastion_tag, var.node_tag] : [var.bastion_tag, var.node_tag, var.ingress_tag])

  name        = each.key
  description = "${var.name}: ${each.key}"
  vpc_id      = var.vpc_id

  tags = { Name = each.key }
}

# Everything may go out (NAT, the internet gateway of the bastion)
resource "aws_vpc_security_group_egress_rule" "all" {
  for_each = aws_security_group.role

  security_group_id = each.value.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "bastion_ssh" {
  for_each = toset(var.bastion_cidrs)

  security_group_id = aws_security_group.role[var.bastion_tag].id
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = each.key
}

resource "aws_vpc_security_group_ingress_rule" "bastion_tailscale" {
  security_group_id = aws_security_group.role[var.bastion_tag].id
  ip_protocol       = "udp"
  from_port         = var.tailscale_port
  to_port           = var.tailscale_port
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "node" {
  for_each = var.managed ? {} : local.node_rules

  security_group_id            = aws_security_group.role[var.node_tag].id
  ip_protocol                  = each.value.protocol
  from_port                    = local.port_range[each.value.port].from
  to_port                      = local.port_range[each.value.port].to
  cidr_ipv4                    = each.value.cidr
  referenced_security_group_id = each.value.source
}

resource "aws_vpc_security_group_ingress_rule" "node_icmp" {
  count = var.managed ? 0 : 1

  security_group_id            = aws_security_group.role[var.node_tag].id
  ip_protocol                  = "icmp"
  from_port                    = -1
  to_port                      = -1
  referenced_security_group_id = aws_security_group.role[var.node_tag].id
}

# the external balancer keeps the client address: the clients themselves must be allowed
resource "aws_vpc_security_group_ingress_rule" "ingress" {
  for_each = var.managed ? {} : local.ingress_rules

  security_group_id = aws_security_group.role[var.ingress_tag].id
  ip_protocol       = "tcp"
  from_port         = local.port_range[each.value.port].from
  to_port           = local.port_range[each.value.port].to
  cidr_ipv4         = each.value.cidr
}

# A database in another cloud: the nodes send it to the bastion (route of the routes module), which forwards it into the tailnet
resource "aws_vpc_security_group_ingress_rule" "forward" {
  count = length(var.forward_cidrs) > 0 ? 1 : 0

  security_group_id            = aws_security_group.role[var.bastion_tag].id
  ip_protocol                  = "tcp"
  from_port                    = var.database_port
  to_port                      = var.database_port
  referenced_security_group_id = aws_security_group.role[var.node_tag].id
}

# EKS: the private endpoint of the API takes this group besides the cluster security group of EKS. Here, before the cluster,
# so nothing waits in a circle. No egress rule: the cluster security group lets the control plane out
resource "aws_security_group" "api" {
  count = var.eks ? 1 : 0

  name        = "${var.name}-api"
  description = "${var.name}: API of EKS"
  vpc_id      = var.vpc_id

  tags = { Name = "${var.name}-api" }
}

resource "aws_vpc_security_group_ingress_rule" "api" {
  count = var.eks ? 1 : 0

  security_group_id            = aws_security_group.api[0].id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = aws_security_group.role[var.bastion_tag].id
}
