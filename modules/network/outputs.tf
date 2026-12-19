output "networks" {
  description = <<-EOT
    The network of every cloud in use (null for a cloud that is not):
      gcp = { id, name, subnet_ids = { private, public }, subnet_networks = { private, public },
              pods_range_name, services_range_name (null for k3s) }
      aws = { id, cidr, internet_gateway_id, subnet_ids = { private = { <zone> = id }, public = { <zone> = id } } }
      azure = { id, name, region, resource_group_name, subnet_ids = { <subnet> = id } }
  EOT
  value = {
    gcp   = one(module.gcp[*].network)
    aws   = one(module.aws[*].network)
    azure = one(module.azure[*].network)
  }
}
