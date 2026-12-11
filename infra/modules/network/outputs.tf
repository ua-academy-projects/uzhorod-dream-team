output "by_cloud" {
  description = "cloud => { network_id, subnet_id, ... } for every cloud with a network; AWS adds public_subnet_id, private_route_table_id, database_subnet_ids; Azure adds public_subnet_id, database_subnet_id, route_table, resource_group, location"
  value = merge(
    { for network in module.gcp : "gcp" => network },
    { for network in module.aws : "aws" => network },
    { for network in module.azure : "azure" => network },
  )
}
