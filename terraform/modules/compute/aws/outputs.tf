output "ids" { value = { for k, v in aws_instance.service : k => v.id } }
output "private_ips" { value = { for k, v in aws_instance.service : k => v.private_ip } }
output "private_dns_names" { value = { for k, v in aws_instance.service : k => v.private_dns } }
output "public_ips" { value = { for k, v in aws_eip.service : k => v.public_ip } }
output "data_disk_ids" { value = { for k, v in aws_ebs_volume.data : k => v.id } }
