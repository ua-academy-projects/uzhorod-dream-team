output "by_cloud" {
  description = "cloud => its managed cluster: { name, zone, api_address }; empty with k3s"
  value = merge(
    { for cluster in module.gcp : "gcp" => cluster },
    { for cluster in module.aws : "aws" => cluster },
    { for cluster in module.azure : "azure" => cluster },
  )
}
