# The ssh key goes into the metadata of every VM (see outputs.tf), the nodes are reached through the bastion.
#
# One service account per VM. What it may do is decided by the role of the VM (config.json iam.roles, by
# instances.<name>.role): roles on the project, on the artifacts (storage.artifacts_prefix of the bucket) and on every secret of the secrets module.
# Every VM gets an account, even one whose role grants nothing: changing the account of a VM requires stopping it,
# changing the roles of the account does not.

locals {
  instances = { for name, vm in var.instances : name => vm if vm.cloud == "gcp" }

  # a role without an entry gets nothing
  grants = {
    for name, vm in local.instances : name => try(var.roles[vm.role], { project = [], artifacts = [], secrets = [] })
  }

  # "<vm>/<role>" => { vm, role }
  project_bindings = {
    for b in flatten([
      for name, g in local.grants : [
        for role in distinct(g.project) : { key = "${name}/${role}", vm = name, role = role }
      ]
    ]) : b.key => b
  }

  # the same keys as on the project
  bucket_bindings = {
    for b in flatten([
      for name, g in local.grants : [
        for role in distinct(g.artifacts) : { key = "${name}/${role}", vm = name, role = role }
      ]
    ]) : b.key => b
  }

  # "<vm>/<secret>/<role>" => { vm, secret_id, role }
  secret_bindings = {
    for b in flatten([
      for name, g in local.grants : [
        for secret, secret_id in var.secret_ids : [
          for role in distinct(g.secrets) : { key = "${name}/${secret}/${role}", vm = name, secret_id = secret_id, role = role }
        ]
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

# The k3s role downloads the credential provider from the artifacts. The state (with secrets) is in the same bucket, so the
# roles hold only for the objects under the artifacts prefix (IAM condition; the bucket has uniform bucket-level access).
# Listing is not covered (it is a bucket permission): the nodes fetch an object by its exact name.
resource "google_storage_bucket_iam_member" "bucket" {
  for_each = local.bucket_bindings

  bucket = var.bucket
  role   = each.value.role
  member = "serviceAccount:${google_service_account.vm[each.value.vm].email}"

  condition {
    title       = "artifacts only"
    description = "objects under ${var.artifacts_prefix}/"
    expression  = "resource.name.startsWith(\"projects/_/buckets/${var.bucket}/objects/${var.artifacts_prefix}/\")"
  }
}

# Only the secrets of the secrets module, not every secret of the project.
resource "google_secret_manager_secret_iam_member" "secret" {
  for_each = local.secret_bindings

  project   = var.project_id
  secret_id = each.value.secret_id
  role      = each.value.role
  member    = "serviceAccount:${google_service_account.vm[each.value.vm].email}"
}
