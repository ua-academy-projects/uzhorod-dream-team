output "security_groups" {
  description = "AWS: network tag => security group id (a VM gets the groups of its tags); empty without AWS"
  value       = try(module.aws[0].security_groups, {})
}
