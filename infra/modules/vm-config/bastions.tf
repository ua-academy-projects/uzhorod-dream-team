# One bastion per cloud in use, from the shared bastion block and the cloud's own settings.
locals {
  # Bastions use the same words: the shared top-level bastion block, then
  # clouds.<cloud>.compute.bastion (shallow merge, the cloud's fields win).
  bastion_config = { for cloud in ["gcp", "aws", "azure"] : cloud => merge(
    try(local.configuration.bastion, {}), local.configuration.clouds[cloud].compute.bastion
  ) if try(local.configuration.clouds[cloud].compute.bastion, null) != null }
  bastion_words = { for cloud, bastion in local.bastion_config : cloud => {
    compute = local.configuration.clouds[cloud].compute
    os      = coalesce(try(bastion.os, null), try(local.configuration.clouds[cloud].compute.defaults.os, null), "INVALID")
  } }
  bastion_common = { for cloud, bastion in local.bastion_config : cloud => {
    machine_type = try(local.bastion_words[cloud].compute.sizes[bastion.size], "INVALID")
    # GCP takes an image path; AWS and Azure keep the key of their compute.images.
    image = cloud == "gcp" ? try(tostring(local.bastion_words[cloud].compute.images[local.bastion_words[cloud].os]), "INVALID") : (
      contains(keys(try(local.bastion_words[cloud].compute.images, {})), local.bastion_words[cloud].os) ? local.bastion_words[cloud].os : "INVALID"
    )
    boot_disk = {
      size_gb = try(bastion.boot_disk.size_gb, cloud == "azure" ? 30 : 10)
      type    = try(local.bastion_words[cloud].compute.disk_types[try(bastion.boot_disk.type, "standard")], "INVALID")
    }
  } }
  gcp_bastion_resolved = try(merge(local.bastion_common.gcp, {
    network_ip = try(cidrhost(local.configuration.clouds.gcp.network.subnet.cidr, local.bastion_config.gcp.ip_index), "INVALID")
  }), null)
  aws_bastion_resolved = try({
    machine_type     = local.bastion_common.aws.machine_type
    image            = local.bastion_common.aws.image
    subnet           = local.bastion_config.aws.subnet
    auth_secret_name = local.bastion_config.aws.auth_secret_name
    boot_disk        = local.bastion_common.aws.boot_disk
  }, null)
  azure_bastion_resolved = try(merge(local.bastion_common.azure, {
    network_ip = try(cidrhost(local.configuration.clouds.azure.network.vm_subnet, local.bastion_config.azure.ip_index), "INVALID")
    ssh_port   = local.configuration.ports.bastion_ssh
  }), null)
}
