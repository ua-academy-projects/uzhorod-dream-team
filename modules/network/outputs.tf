output "networks" {
  description = <<-EOT
    The network of every cloud in use (null for a cloud that is not):
      gcp = { id, name, subnet_ids = { private, public }, subnet_networks = { private, public },
              pods_range_name, services_range_name (null for k3s) }
      aws = { id, cidr, internet_gateway_id, subnet_ids = { private = { <zone> = id }, public = { <zone> = id } },
              ingress = { name (allocation id), address } (Elastic IP for the ingress of EKS, null without it) }
      azure = { id, name, region, resource_group_name, resource_group_id, subnet_ids = { <subnet> = id }, private_cidr,
                ingress = { name, address } (static IP for the ingress of AKS, null without it) }
  EOT
  value = {
    gcp   = one(module.gcp[*].network)
    aws   = one(module.aws[*].network)
    azure = one(module.azure[*].network)
  }
}
