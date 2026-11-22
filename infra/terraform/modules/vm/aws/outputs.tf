output "instances" {
  value = {
    for name, vm in aws_instance.vms : name => {
      name         = vm.tags.Name
      instance_id  = vm.id
      zone         = vm.availability_zone
      private_ip   = vm.private_ip
      public_ip    = try(var.network.public_ips[name], vm.public_ip == "" ? null : vm.public_ip)
      data_disk_id = try(aws_ebs_volume.data[name].id, null)
    }
  }
}

output "bastion" {
  value = {
    name       = aws_instance.bastion.tags.Name
    zone       = aws_instance.bastion.availability_zone
    private_ip = aws_instance.bastion.private_ip
    public_ip  = var.network.bastion_public_ip
  }
}
