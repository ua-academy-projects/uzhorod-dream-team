output "security_groups" {
  description = "AWS: network tag => security group id (a VM gets the groups of its tags); empty without AWS"
  value       = try(module.aws[0].security_groups, {})
}

output "application_security_groups" {
  description = "Azure: network tag => application security group id (a NIC joins the groups of its tags); empty without Azure"
  value       = try(module.azure[0].application_security_groups, {})
}
