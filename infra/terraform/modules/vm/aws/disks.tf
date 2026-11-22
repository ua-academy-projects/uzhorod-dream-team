resource "aws_ebs_volume" "data" {
  for_each = { for name, vm in var.vms : name => vm if vm.data_disk != null }

  availability_zone = local.zone
  size              = each.value.data_disk.size_gb
  type              = local.mappings.disk_types[each.value.data_disk.type]

  tags = {
    Name = "${var.cfg.name_prefix}-${each.key}-${each.value.data_disk.name}"
  }
}

resource "aws_volume_attachment" "data" {
  for_each = aws_ebs_volume.data

  device_name = "/dev/sdf"
  volume_id   = each.value.id
  instance_id = aws_instance.vms[each.key].id
}
