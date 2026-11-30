output "attach" {
  description = "The security groups a VM gets, by what it is (no k3s in AWS yet)"
  value       = { bastion = [aws_security_group.bastion.id], vm = [aws_security_group.vm.id], k3s = [] }
}
