locals {
  bastion_name = "${var.cfg.name_prefix}-bastion"
  bastion_user_data = templatefile("${path.module}/../templates/bastion.cloud-config.tftpl", {
    install_cli   = file("${path.module}/scripts/install-cli.sh")
    read_auth_key = file("${path.module}/scripts/read-auth-key.sh")
    bastion       = file("${path.module}/../scripts/bastion.sh")
    environment = {
      AWS_REGION       = local.region
      AUTH_KEY_SECRET  = var.cfg.tailscale.auth_key_secret
      ROUTER_TAG       = var.cfg.tailscale.router_tag
      ROUTER_HOSTNAME  = "${var.cfg.name_prefix}-aws-router"
      ADVERTISE_ROUTES = join(",", sort([for subnet in var.cfg.network.subnets.aws : subnet.cidr]))
      PERMIT_OPEN      = join(" ", sort([for vm in values(var.vms) : "${vm.private_ip}:22"]))
    }
  })
}

data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "tailscale_auth_key" {
  statement {
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.tailscale_auth_key.arn]
  }
}

resource "aws_iam_role" "bastion" {
  name               = local.bastion_name
  path               = "/${var.cfg.name_prefix}/"
  description        = "Kyiv Air Bastion"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

resource "aws_iam_role_policy" "tailscale_auth_key" {
  name   = "${var.cfg.name_prefix}-tailscale-auth-key"
  role   = aws_iam_role.bastion.name
  policy = data.aws_iam_policy_document.tailscale_auth_key.json
}

resource "aws_iam_instance_profile" "bastion" {
  name = aws_iam_role.bastion.name
  path = aws_iam_role.bastion.path
  role = aws_iam_role.bastion.name
}

resource "aws_instance" "bastion" {
  ami                         = data.aws_ami.images[var.bastion.boot_disk.image].id
  instance_type               = local.mappings.vm_sizes[var.bastion.size]
  key_name                    = var.cfg.aws.key_pair
  iam_instance_profile        = aws_iam_instance_profile.bastion.name
  user_data                   = local.bastion_user_data
  user_data_replace_on_change = true

  primary_network_interface {
    network_interface_id = var.network.bastion_network_interface_id
  }

  root_block_device {
    volume_size = var.bastion.boot_disk.size_gb
    volume_type = local.mappings.disk_types[var.bastion.boot_disk.type]
  }

  metadata_options {
    http_tokens = "required"
  }

  tags = {
    Name   = local.bastion_name
    Groups = "bastion"
    Image  = var.bastion.boot_disk.image
  }

  lifecycle {
    ignore_changes = [ami]
  }

  depends_on = [aws_iam_role_policy.tailscale_auth_key, aws_secretsmanager_secret_version.tailscale_auth_key]
}
