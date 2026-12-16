output "bastion_ips" {
  description = "cloud => its bastion's public address: the only public addresses"
  value       = module.vm.bastion_ips
}

output "ssh" {
  description = "Log in to a VM through the bastion (the bastion itself has no shell), with ssh.key_file"
  value       = module.vm.ssh
}

output "secrets" {
  description = "The secrets to fill in, per cloud (Terraform makes them empty), and the VMs that read each"
  value       = module.secrets.readers
}

output "database" {
  description = "Which PostgreSQL the application uses (database.type), and its private address"
  value = {
    type    = jsondecode(file("${path.module}/../../config.json")).database.type
    address = module.database.address
  }
}

output "dashboard_url" {
  description = "The CityBikes overview dashboard"
  value       = module.monitoring.dashboard_url
}

output "k3s_api_address" {
  description = "The private address of the k3s API (its load balancer, port 6443)"
  value       = module.load_balancer.k3s_api_address
}

output "kubernetes" {
  description = "cloud => its managed cluster (name, zone, private API address); for GKE: gcloud container clusters get-credentials <name> --zone <zone> --internal-ip"
  value       = module.kubernetes.by_cloud
}
