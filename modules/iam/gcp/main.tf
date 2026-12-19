# The ssh key goes into the metadata of every VM (see outputs.tf), the nodes are reached through the bastion.
#
# One service account per VM, with the project roles of its role (config.json iam.roles, by instances.<name>.role): the Ops
# Agent writes logs and metrics with it. The secrets and the images are not reachable with it: the cluster reads them through
# Workload Identity Federation (External Secrets, main.tf of the root), so a pod cannot take them from the metadata server.
# Every VM gets an account, even one whose role grants nothing: changing the account of a VM requires stopping it,
# changing the roles of the account does not.

locals {
  instances = { for name, vm in var.instances : name => vm if vm.cloud == "gcp" }

  # "<vm>/<role>" => { vm, role }; a role without an entry in iam.roles gets nothing
  project_bindings = {
    for b in flatten([
      for name, vm in local.instances : [
        for role in distinct(try(var.roles[vm.role].project, [])) : { key = "${name}/${role}", vm = name, role = role }
      ]
    ]) : b.key => b
  }
}

resource "google_service_account" "vm" {
  for_each = local.instances

  project      = var.project_id
  account_id   = each.key
  display_name = "${var.name} VM ${each.key}"
}

# The *_iam_member resources only add their own binding: the other members of a role are not touched.
resource "google_project_iam_member" "vm" {
  for_each = local.project_bindings

  project = var.project_id
  role    = each.value.role
  member  = "serviceAccount:${google_service_account.vm[each.value.vm].email}"
}
