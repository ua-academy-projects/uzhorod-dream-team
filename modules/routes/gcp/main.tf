resource "google_compute_router" "nat" {
  name    = "${var.name}-router"
  region  = var.region
  network = var.network
}

# Cloud NAT: internet egress for nodes without external IPs
resource "google_compute_router_nat" "nat" {
  name                               = "${var.name}-nat"
  router                             = google_compute_router.nat.name
  region                             = google_compute_router.nat.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  dynamic "subnetwork" {
    for_each = var.subnet_ids

    content {
      name                    = subnetwork.value
      source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
    }
  }
}

# A database in another cloud: through the bastion (Tailscale subnet router, can_ip_forward). Only the private subnet needs it,
# the bastion takes it from the tailnet itself; the route applies to the whole VPC, the firewall lets only the nodes through.
resource "google_compute_route" "forward" {
  for_each = toset(var.forward_cidrs)

  name        = "${var.name}-via-bastion-${replace(replace(each.key, ".", "-"), "/", "-")}"
  network     = var.network
  dest_range  = each.key
  next_hop_ip = var.forward_ip
  priority    = 900
}
