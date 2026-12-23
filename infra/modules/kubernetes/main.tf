locals {
  cloud = var.kubernetes.type == "managed" ? var.kubernetes.cloud : ""
}

module "gke" {
  source = "./gke"
  count  = local.cloud == "gcp" ? 1 : 0

  project_id           = var.config.project.id
  name                 = var.kubernetes.name
  zone                 = var.locations.gcp.zone
  kubernetes_version   = var.kubernetes.version
  network_id           = var.network.gcp.network_id
  subnetwork_id        = var.network.gcp.subnetwork_id
  pods_range_name      = var.network.gcp.pods_range_name
  services_range_name  = var.network.gcp.services_range_name
  authorized_networks  = concat(sort(values(var.subnets)), ["100.64.0.0/10"])
  node_pool            = var.kubernetes.node_pool
  node_service_account = var.gke_node_email
}

module "aks" {
  source = "./aks"
  count  = local.cloud == "azure" ? 1 : 0

  name                = var.kubernetes.name
  resource_group_name = var.network.azure.resource_group_name
  location            = var.network.azure.location
  zone                = var.locations.azure.zone
  kubernetes_version  = var.kubernetes.version
  vnet_id             = var.network.azure.vnet_id
  subnet_id           = var.network.azure.subnet_id
  apiserver_subnet_id = var.network.azure.apiserver_subnet_id
  pod_cidr            = var.kubernetes.pod_cidr
  service_cidr        = var.kubernetes.service_cidr
  node_pool           = var.kubernetes.node_pool
  prefix              = var.config.project.name_prefix
  monitoring          = var.monitoring
}

module "eks" {
  source = "./eks"
  count  = local.cloud == "aws" ? 1 : 0

  name               = var.kubernetes.name
  region             = var.locations.aws.region
  kubernetes_version = var.kubernetes.version
  subnet_ids         = var.network.aws.eks_subnet_ids
  security_group_ids = var.eks_security_group_ids
  service_cidr       = var.kubernetes.service_cidr
  node_pool          = var.kubernetes.node_pool
  prefix             = var.config.project.name_prefix
  monitoring         = var.monitoring
}
