resource "google_iam_workload_identity_pool" "k3s" {
  project                   = var.cfg.gcp.project_id
  workload_identity_pool_id = var.cfg.k8s.workload_identity_pool
  display_name              = "Kyiv Air k3s"
  description               = "Kubernetes service accounts of the k3s cluster"
}

resource "google_service_account" "image_puller" {
  project      = var.cfg.gcp.project_id
  account_id   = "${var.cfg.name_prefix}-image-puller"
  display_name = "Kyiv Air Image Puller"
  description  = "Pulls images from the registry for the k3s cluster"
}

locals {
  principals = {
    for name, service in var.cfg.services : name => join("/", [
      "principal://iam.googleapis.com",
      google_iam_workload_identity_pool.k3s.name,
      "subject/system:serviceaccount:${coalesce(service.namespace, var.cfg.k8s.namespace)}:${name}",
    ])
  }
}
