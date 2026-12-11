output "attach" {
  description = "Nothing to attach to a VM: in Azure the rules sit on the subnets (bastion: public, the others: private)"
  value       = { bastion = [], vm = [], k3s = [] }
}
