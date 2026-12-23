locals {
  name = "${var.name_prefix}-aws-jump"
}

data "aws_ssm_parameter" "ami" {
  name = var.spec.image
}

data "aws_caller_identity" "current" {}

resource "aws_iam_role" "bastion" {
  name = "${var.name_prefix}-aws-jump"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "tailscale" {
  name = "tailscale-auth-key"
  role = aws_iam_role.bastion.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ssm:GetParameter"]
      Resource = "arn:aws:ssm:${var.region}:${data.aws_caller_identity.current.account_id}:parameter${var.parameter}"
    }]
  })
}

resource "aws_iam_instance_profile" "bastion" {
  name = "${var.name_prefix}-aws-jump"
  role = aws_iam_role.bastion.name
}

resource "aws_instance" "bastion" {
  ami                    = data.aws_ssm_parameter.ami.insecure_value
  instance_type          = var.spec.machine_type
  subnet_id              = var.subnet_id
  private_ip             = var.spec.ip
  vpc_security_group_ids = var.security_group_ids
  user_data              = var.user_data
  source_dest_check      = false
  iam_instance_profile   = aws_iam_instance_profile.bastion.name

  root_block_device {
    volume_type           = var.spec.disk_type
    volume_size           = var.spec.disk_gb
    iops                  = contains(["io1", "io2"], var.spec.disk_type) ? 3000 : null
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  tags = {
    Name         = local.name
    "iss-prefix" = var.name_prefix
    "iss-key"    = "jump"
    "iss-role"   = "bastion"
  }

  lifecycle {
    ignore_changes = [ami, user_data]
  }
}

resource "aws_eip" "external" {
  domain   = "vpc"
  instance = aws_instance.bastion.id

  tags = {
    Name = "${local.name}-external"
  }
}

resource "aws_route" "to_peer" {
  for_each = toset(var.routed_cidrs)

  route_table_id         = var.route_table_id
  destination_cidr_block = each.value
  network_interface_id   = aws_instance.bastion.primary_network_interface_id
}
