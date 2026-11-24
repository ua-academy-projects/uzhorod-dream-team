resource "aws_instance" "service" {
  for_each                    = var.instances
  ami                         = each.value.ami
  instance_type               = each.value.instance_type
  availability_zone           = each.value.zone
  subnet_id                   = var.subnet_ids[each.value.subnet]
  associate_public_ip_address = each.value.public
  vpc_security_group_ids      = [var.security_group_ids[each.key]]
  iam_instance_profile        = var.profiles[each.key]
  monitoring                  = true
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }
  root_block_device {
    volume_size           = each.value.disk_size
    volume_type           = each.value.boot_disk_type
    encrypted             = true
    delete_on_termination = false
  }
  tags = { Name = coalesce(each.value.name, "${var.name}-${each.key}"), Service = each.key }
  lifecycle { prevent_destroy = true }
}

locals {
  data_disks = merge({}, [for vm_key, vm in var.instances : {
    for disk_key, disk in vm.data_disks : "${vm_key}/${disk_key}" => merge(disk, {
      vm_key   = vm_key
      disk_key = disk_key
    })
  }]...)
}

resource "aws_ebs_volume" "data" {
  for_each          = local.data_disks
  availability_zone = aws_instance.service[each.value.vm_key].availability_zone
  size              = each.value.size_gb
  type              = each.value.type
  encrypted         = true
  tags              = { Name = "${var.name}-${each.value.vm_key}-${each.value.disk_key}" }
  lifecycle { prevent_destroy = true }
}

resource "aws_volume_attachment" "data" {
  for_each    = local.data_disks
  device_name = each.value.device_name
  volume_id   = aws_ebs_volume.data[each.key].id
  instance_id = aws_instance.service[each.value.vm_key].id
}
resource "aws_eip" "service" {
  for_each = { for k, v in var.instances : k => v if v.public }
  domain   = "vpc"
  instance = aws_instance.service[each.key].id
}
