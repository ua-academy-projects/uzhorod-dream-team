resource "aws_route" "to_gcp" {
  for_each = var.aws_route_tables

  route_table_id         = each.value
  destination_cidr_block = var.gcp_cidr
  network_interface_id   = var.aws_router_eni
}

resource "google_compute_route" "to_aws" {
  for_each = toset(var.aws_private_cidrs)

  name        = "intercloud-to-aws-${replace(replace(each.value, ".", "-"), "/", "-")}"
  network     = var.gcp_network_id
  dest_range  = each.value
  next_hop_ip = var.gcp_router_ip
  priority    = 900
}

