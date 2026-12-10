output "ids" {
  description = "EC2 instance IDs keyed by VM resource key."
  value       = { for k, v in aws_instance.service : k => v.id }
}
output "private_ips" {
  description = "Private IPv4 addresses keyed by VM resource key."
  value       = { for k, v in aws_instance.service : k => v.private_ip }
}
output "private_dns_names" {
  description = "EC2 private DNS names keyed by VM resource key."
  value       = { for k, v in aws_instance.service : k => v.private_dns }
}
output "public_ips" {
  description = "Elastic IP addresses of public VMs, keyed by VM resource key."
  value       = { for k, v in aws_eip.service : k => v.public_ip }
}
output "data_disk_ids" {
  description = "EBS data volume IDs keyed by \"<vm>/<disk>\"."
  value       = { for k, v in aws_ebs_volume.data : k => v.id }
}
output "bastion_private_ip" {
  description = "Private IPv4 address of the AWS bastion/router, or null when it is not created."
  value       = try(aws_instance.bastion["bastion"].private_ip, null)
}
output "bastion_network_interface_id" {
  description = "Primary ENI of the AWS bastion, used as the next hop for intercloud routes."
  value       = try(aws_instance.bastion["bastion"].primary_network_interface_id, null)
}
