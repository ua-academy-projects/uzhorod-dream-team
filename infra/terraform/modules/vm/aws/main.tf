resource "aws_instance" "vms" {
  for_each = var.vms

  ami                         = data.aws_ami.images[each.value.boot_disk.image].id
  instance_type               = local.mappings.vm_sizes[each.value.size]
  subnet_id                   = var.network.subnet_ids[each.value.subnet]
  private_ip                  = each.value.private_ip
  vpc_security_group_ids      = [for group in sort(tolist(each.value.groups)) : var.network.security_group_ids[group]]
  associate_public_ip_address = each.value.public_ip == "ephemeral"
  key_name                    = var.cfg.aws.key_pair
  iam_instance_profile        = try(var.identities[each.key].instance_profile, null)

  root_block_device {
    volume_size = each.value.boot_disk.size_gb
    volume_type = local.mappings.disk_types[each.value.boot_disk.type]
  }

  metadata_options {
    http_tokens = "required"
  }

  tags = {
    Name   = "${var.cfg.name_prefix}-${each.key}"
    Groups = join(",", sort(tolist(each.value.groups)))
    Image  = each.value.boot_disk.image
  }

  lifecycle {
    ignore_changes = [ami]
  }
}

resource "aws_eip_association" "vms" {
  for_each = { for name, vm in var.vms : name => vm if vm.public_ip == "static" }

  allocation_id = var.network.eip_allocation_ids[each.key]
  instance_id   = aws_instance.vms[each.key].id
}
