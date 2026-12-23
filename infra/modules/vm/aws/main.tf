locals {
  name = "${var.name_prefix}-${var.key}"
}

data "aws_ssm_parameter" "ami" {
  name = var.spec.image
}

resource "aws_instance" "vm" {
  ami                    = data.aws_ssm_parameter.ami.insecure_value
  instance_type          = var.spec.machine_type
  subnet_id              = var.subnet_id
  private_ip             = var.spec.ip
  vpc_security_group_ids = var.security_group_ids
  user_data              = var.user_data
  iam_instance_profile   = var.instance_profile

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
    "iss-key"    = var.key
    "iss-role"   = var.spec.role == "server" ? "k3s" : "k3s-agent"
  }

  lifecycle {
    ignore_changes = [ami, user_data]
  }
}
