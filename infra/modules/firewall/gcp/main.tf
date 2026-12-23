locals {
  iap_range = "35.235.240.0/20"
  tailnet   = "100.64.0.0/10"
  b         = var.bastion
  ssh_port  = tostring(var.common.ssh_port)
  forward   = [{ protocol = "tcp", ports = [] }, { protocol = "udp", ports = [] }, { protocol = "icmp", ports = [] }]
  k3s_nodes = [{ protocol = "tcp", ports = ["10250"] }, { protocol = "udp", ports = ["8472"] }]
  k3s_api   = [{ protocol = "tcp", ports = ["6443"] }]
  k3s_etcd  = [{ protocol = "tcp", ports = ["2379-2380"] }]
  peers     = length(var.peer_cidrs) > 0

  rules = merge(
    local.b != null && try(local.b.ssh, false) ? {
      bastion-ssh = { source_ranges = var.common.admin_cidrs, source_tags = null, target_tags = ["bastion"], allow = [{ protocol = "tcp", ports = [local.ssh_port] }] }
    } : {},
    local.b != null ? {
      bastion-iap     = { source_ranges = [local.iap_range], source_tags = null, target_tags = ["bastion"], allow = [{ protocol = "tcp", ports = [local.ssh_port] }] }
      bastion-forward = { source_ranges = compact([var.subnet_cidr, var.psa_cidr]), source_tags = null, target_tags = ["bastion"], allow = local.forward }
    } : {},
    local.b != null ? {
      bastion-tailscale = { source_ranges = ["0.0.0.0/0"], source_tags = null, target_tags = ["bastion"], allow = [{ protocol = "udp", ports = [tostring(var.common.udp_port)] }] }
    } : {},
    {
      admin-ssh = { source_ranges = [local.tailnet, local.iap_range], source_tags = ["bastion"], target_tags = ["internal"], allow = [{ protocol = "tcp", ports = ["22"] }] }
    },
    { for k, v in {
      admin-api = { source_ranges = [local.tailnet], source_tags = ["bastion"], target_tags = ["k3s-server"], allow = local.k3s_api }
      k3s-nodes = { source_ranges = null, source_tags = ["k3s"], target_tags = ["k3s"], allow = local.k3s_nodes }
      k3s-api   = { source_ranges = null, source_tags = ["k3s"], target_tags = ["k3s-server"], allow = local.k3s_api }
      k3s-etcd  = { source_ranges = null, source_tags = ["k3s-server"], target_tags = ["k3s-server"], allow = local.k3s_etcd }
    } : k => v if !var.managed },
    local.peers && !var.managed ? {
      k3s-peer-nodes = { source_ranges = var.peer_cidrs, source_tags = null, target_tags = ["k3s"], allow = local.k3s_nodes }
      k3s-peer-api   = { source_ranges = var.peer_cidrs, source_tags = null, target_tags = ["k3s-server"], allow = local.k3s_api }
      k3s-peer-etcd  = { source_ranges = var.peer_cidrs, source_tags = null, target_tags = ["k3s-server"], allow = local.k3s_etcd }
    } : {},
  )
}

resource "google_compute_firewall" "rule" {
  for_each = local.rules

  name          = "${var.common.name_prefix}-allow-${each.key}"
  network       = var.network_id
  direction     = "INGRESS"
  source_ranges = each.value.source_ranges
  source_tags   = each.value.source_tags
  target_tags   = each.value.target_tags

  dynamic "allow" {
    for_each = each.value.allow

    content {
      protocol = allow.value.protocol
      ports    = length(allow.value.ports) > 0 ? allow.value.ports : null
    }
  }
}
