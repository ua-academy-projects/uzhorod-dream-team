output "dashboard_url" {
  description = "The cluster's dashboard in each cloud's console"
  value = merge(
    { for gcp in module.gcp : "gcp" => gcp.dashboard_url },
    { for aws in module.aws : "aws" => aws.dashboard_url },
    { for azure in module.azure : "azure" => azure.dashboard_url },
  )
}
