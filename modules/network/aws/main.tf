# A VPC with a public and a private subnet in every zone of providers.aws.zones: AWS subnets live in one zone each.
# The CIDR of a kind (config.json subnets.<kind>.cidr) is split into /+4 blocks, one per zone in name order.

locals {
  zones = sort(var.zones)

  # "<kind>/<zone>" => { kind, zone, cidr, name }
  subnets = merge([
    for kind, s in var.subnets : {
      for i, zone in local.zones : "${kind}/${zone}" => {
        kind = kind
        zone = zone
        cidr = cidrsubnet(s.cidr, 4, i)
        name = "${s.name}-${zone}"
      }
    }
  ]...)
}

resource "aws_vpc" "main" {
  cidr_block           = var.cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.name}-vpc" }
}

resource "aws_internet_gateway" "public" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${var.name}-igw" }
}

resource "aws_subnet" "subnet" {
  for_each = local.subnets

  vpc_id            = aws_vpc.main.id
  cidr_block        = each.value.cidr
  availability_zone = each.value.zone

  # public addresses only where asked for (the bastion), not for everything in the subnet
  map_public_ip_on_launch = false

  tags = { Name = each.value.name, tier = each.value.kind }
}

# The address of the ingress of EKS: the NLB of the Service of Traefik takes it (ansible role platform, AWS Load Balancer
# Controller). Here, not in modules/kubernetes, as the public IP of AKS. One address: the NLB lives in one public subnet
resource "aws_eip" "ingress" {
  count = var.managed ? 1 : 0

  domain = "vpc"

  tags = { Name = "${var.name}-eks-ingress" }
}
