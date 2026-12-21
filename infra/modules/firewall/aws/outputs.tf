output "attach" {
  description = "The security groups a VM gets, by what it is (a k3s node gets vm + k3s)"
  value       = { bastion = [aws_security_group.bastion.id], vm = [aws_security_group.vm.id], k3s = aws_security_group.k3s[*].id }
}
