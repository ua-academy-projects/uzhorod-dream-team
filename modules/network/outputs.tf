output "networks" {
  description = <<-EOT
    The network of every cloud in use (null for a cloud that is not):
      gcp = { id, name, subnet_ids = { private, public }, subnet_networks = { private, public } }
      aws = { id, cidr, internet_gateway_id, subnet_ids = { private = { <zone> = id }, public = { <zone> = id } } }
  EOT
  value = {
    gcp = one(module.gcp[*].network)
    aws = one(module.aws[*].network)
  }
}
