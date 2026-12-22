output "network" {
  value = {
    id                  = aws_vpc.main.id
    cidr                = aws_vpc.main.cidr_block
    internet_gateway_id = aws_internet_gateway.public.id
    # keyed by kind and zone from the config, so they can be for_each keys at plan time
    subnet_ids = {
      for kind in keys(var.subnets) : kind => {
        for key, s in local.subnets : s.zone => aws_subnet.subnet[key].id if s.kind == kind
      }
    }
    # EKS: the Elastic IP of the ingress; name = its allocation id, the one the annotation of the NLB takes (null without EKS)
    ingress = one([for ip in aws_eip.ingress : { name = ip.allocation_id, address = ip.public_ip }])
  }
}
