data "aws_ami" "image" {
  for_each    = var.images
  owners      = [each.value.owner_id]
  most_recent = true

  filter {
    name   = "name"
    values = [each.value.name_pattern]
  }

  filter {
    name   = "architecture"
    values = [each.value.architecture]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }
}

resource "aws_instance" "service" {
  for_each                    = var.instances
  ami                         = data.aws_ami.image[each.value.image].id
  instance_type               = each.value.instance_type
  availability_zone           = each.value.zone
  subnet_id                   = var.subnet_ids[each.value.subnet]
  private_ip                  = each.value.network_ip
  associate_public_ip_address = each.value.public
  vpc_security_group_ids      = [for group in each.value.network_groups : var.security_group_ids[group]]
  iam_instance_profile        = var.profiles[each.key]
  monitoring                  = true
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }
  root_block_device {
    volume_size = each.value.disk_size
    volume_type = each.value.boot_disk_type
    encrypted   = true
    # This is a rebuildable internship environment; avoid billing for orphaned
    # root volumes when an EC2 instance is replaced. Stateful data belongs on
    # explicitly configured data_disks, which remain lifecycle-protected.
    delete_on_termination = true
  }
  tags = {
    Name    = coalesce(each.value.name, "${var.name}-${each.key}")
    Service = each.key
    Groups  = join(",", sort(tolist(each.value.groups)))
  }
  lifecycle {
    # The selected AMI initializes new instances; routine discovery of a newer
    # image does not silently replace stateful service VMs.
    ignore_changes = [ami]
  }
}

data "aws_secretsmanager_secret" "router_auth" {
  count = var.router_enabled ? 1 : 0
  name  = var.bastion.auth_secret_name
}

data "aws_iam_policy_document" "bastion_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "bastion" {
  count              = length(var.instances) > 0 ? 1 : 0
  name               = "${var.name}-bastion"
  assume_role_policy = data.aws_iam_policy_document.bastion_assume.json
}

resource "aws_iam_role_policy_attachment" "bastion_ssm" {
  count      = length(var.instances) > 0 ? 1 : 0
  role       = aws_iam_role.bastion[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "bastion_router_secret" {
  count = var.router_enabled ? 1 : 0
  name  = "${var.name}-bastion-router-secret"
  role  = aws_iam_role.bastion[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = data.aws_secretsmanager_secret.router_auth[0].arn
    }]
  })
}

resource "aws_iam_instance_profile" "bastion" {
  count = length(var.instances) > 0 ? 1 : 0
  name  = "${var.name}-bastion"
  role  = aws_iam_role.bastion[0].name
}

resource "aws_instance" "bastion" {
  for_each               = length(var.instances) > 0 ? { bastion = var.bastion } : {}
  ami                    = data.aws_ami.image[each.value.image].id
  instance_type          = each.value.machine_type
  subnet_id              = var.subnet_ids[each.value.subnet]
  vpc_security_group_ids = [var.bastion_sg_id]
  iam_instance_profile   = aws_iam_instance_profile.bastion[0].name
  source_dest_check      = !var.router_enabled
  monitoring             = true
  user_data = var.router_enabled ? templatefile("${path.module}/scripts/router-bootstrap.sh.tftpl", {
    region      = var.region
    secret_name = each.value.auth_secret_name
    hostname    = "${var.name}-aws-router"
    local_cidrs = join(",", var.network_cidrs)
  }) : null
  # Rebuild the stateless router when bootstrap changes so cloud-init reruns.
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_size           = each.value.boot_disk.size_gb
    volume_type           = each.value.boot_disk.type
    encrypted             = true
    delete_on_termination = true
  }

  tags = { Name = "${var.name}-bastion", Service = "bastion", Groups = "" }
  lifecycle {
    ignore_changes = [ami]
  }
  depends_on = [aws_iam_role_policy_attachment.bastion_ssm, aws_iam_role_policy.bastion_router_secret]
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
