# SSH config for manual access: the bastions directly, the nodes through ProxyJump of the bastion of their cloud.
# On the tailnet the nodes are also reachable directly by their private address.
# The file path is config.json ssh.config_file.

locals {
  ssh_config_file = pathexpand(local.config.ssh.config_file)
}

resource "local_file" "ssh_config" {
  filename        = local.ssh_config_file
  file_permission = "0600"

  content = templatefile("${path.module}/templates/ssh_config.tftpl", {
    include_path  = abspath(local.ssh_config_file)
    user          = local.config.ssh.user
    identity_file = trimsuffix(local.config.ssh.public_key, ".pub")
    # a stopped bastion has no external IP
    bastions = { for name, b in module.bastion.bastions : name => coalesce(b.public_ip, "bastion-has-no-public-ip") }
    # each node through the bastion of its cloud
    nodes = {
      for name, vm in module.instances.instances : name => {
        ip      = vm.private_ip
        bastion = "${local.config.bastion.name}-${local.instances[name].cloud}"
      }
    }
  })
}

output "ssh_config_path" {
  value = abspath(local_file.ssh_config.filename)
}
