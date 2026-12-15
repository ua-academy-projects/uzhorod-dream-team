# EC2 instances. The network tags of a VM become its security groups (firewall module), the image is an SSM parameter
# ("ssm:<name>" in config.json, Canonical publishes the current Ubuntu AMIs there).

locals {
  instances = { for name, vm in var.instances : name => vm if vm.cloud == "aws" }
}

data "aws_ssm_parameter" "image" {
  for_each = toset([for vm in local.instances : trimprefix(vm.image, "ssm:")])

  name = each.key
}

resource "aws_instance" "vm" {
  for_each = local.instances

  ami                         = data.aws_ssm_parameter.image[trimprefix(each.value.image, "ssm:")].insecure_value
  instance_type               = each.value.machine_type
  subnet_id                   = var.subnet_ids[each.value.subnet][each.value.zone]
  vpc_security_group_ids      = [for tag in each.value.tags : var.security_groups[tag]]
  associate_public_ip_address = each.value.public_ip
  key_name                    = var.access["aws"].key_name
  iam_instance_profile        = lookup(var.instance_profiles, each.key, null)
  # the bastion is a Tailscale subnet router: it forwards packets that are not its own
  source_dest_check = each.value.role != "bastion"

  # the host name is the VM name, as in GCP: k3s names its node after it
  user_data = <<-EOT
    #cloud-config
    hostname: ${each.key}
    preserve_hostname: false
  EOT

  root_block_device {
    volume_size = each.value.disk_size_gb
    volume_type = each.value.disk_type
    encrypted   = true
  }

  # IMDSv2 only; hop limit 2 so that pods (External Secrets) also get the credentials of the instance profile
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  tags = {
    Name    = each.key
    project = var.name
    role    = each.value.role
  }

  # A new AMI in SSM must not recreate the VMs. To update deliberately: terraform apply -replace=<instance address>
  lifecycle {
    ignore_changes = [ami]
  }
}
