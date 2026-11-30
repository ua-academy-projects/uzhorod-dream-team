output "by_cloud" {
  description = "cloud => what a VM gets so the rules apply to it: { bastion = [...], vm = [...], k3s = [...] } (GCP: network tags, AWS: security groups); a k3s node gets vm + k3s"
  value = merge(
    { for firewall in module.gcp : "gcp" => firewall.attach },
    { for firewall in module.aws : "aws" => firewall.attach },
  )
}
