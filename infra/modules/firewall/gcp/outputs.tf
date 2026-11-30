output "attach" {
  description = "The network tags a VM gets, by what it is: the rules above match them (an ordinary VM needs none)"
  value       = { bastion = [local.tags.bastion], vm = [], k3s = [local.tags.k3s] }
}
