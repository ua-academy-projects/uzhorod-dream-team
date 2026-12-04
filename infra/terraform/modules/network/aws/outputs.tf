output "network_id" {
  value = aws_vpc.main.id
}

output "subnet_ids" {
  value = { for name, subnet in aws_subnet.subnets : name => subnet.id }
}

output "security_group_ids" {
  value = { for name, group in aws_security_group.groups : name => group.id }
}

output "public_ips" {
  value = { for name, eip in aws_eip.public : name => eip.public_ip }
}

output "eip_allocation_ids" {
  value = { for name, eip in aws_eip.public : name => eip.id }
}

output "route_table_id" {
  value = aws_route_table.main.id
}

output "bastion_network_interface_id" {
  value = aws_network_interface.bastion.id

  depends_on = [aws_route.nat, aws_route_table_association.subnets]
}

output "vms" {
  value = {
    for name, vm in var.vms : name => {
      subnet_id = aws_subnet.subnets[vm.subnet].id
      public_ip = vm.public_ip
    }
  }
  description = "Placement of this cloud's VMs: subnet ID and public IP mode (none, ephemeral or static)"
}
