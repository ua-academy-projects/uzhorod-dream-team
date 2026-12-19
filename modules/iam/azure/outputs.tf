# Only the ssh key of the VMs so far (no managed identities yet)
output "access" {
  value = {
    azure = {
      user       = var.ssh_user
      public_key = chomp(file(pathexpand(var.public_key_path)))
    }
  }
}
