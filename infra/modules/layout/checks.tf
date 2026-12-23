output "checks" {
  value = true
  precondition {
    condition     = length(local.missing_clouds) == 0 && can(var.config.clouds.gcp)
    error_message = "clouds.gcp is always required, and clouds.<cloud> for provider and every vms.<key>.cloud; missing: ${join(", ", local.missing_clouds)}."
  }

  precondition {
    condition     = length(local.bad_places) == 0
    error_message = "project.region/zone (or clouds.<cloud>.place) must name a region and a zone key of every cloud in clouds: ${join("; ", local.bad_places)}."
  }

  precondition {
    condition     = length(local.foreign_zones) == 0
    error_message = "Every zone must belong to its region (the region name followed by anything but a digit): ${join(", ", local.foreign_zones)}."
  }

  precondition {
    condition     = length(local.no_router) == 0
    error_message = "Every cloud with VMs needs clouds.<cloud>.bastion, the Tailscale router Ansible reaches its VMs through; missing for: ${join(", ", local.no_router)}."
  }

  precondition {
    condition     = length(local.catalog_errors) == 0
    error_message = "Every machine_type, image and disk_type must name an entry of the catalog of the VM's cloud: ${join("; ", local.catalog_errors)}."
  }

  precondition {
    condition     = length(local.duplicate_ips) == 0
    error_message = "Every IP in vms.*.ip and clouds.*.bastion.ip must be unique; used twice: ${join(", ", local.duplicate_ips)}."
  }

  precondition {
    condition     = length(local.outside) == 0
    error_message = "Every VM IP must lie in clouds.<cloud>.subnet_cidr of its cloud (AWS bastion: public_subnet_cidr); moving a VM to another cloud changes cloud and ip together: ${join("; ", local.outside)}."
  }

  precondition {
    condition     = length(local.reserved) == 0
    error_message = "Reserved addresses (GCP: first two and last two of a subnet; AWS and Azure: first four and the last): ${join("; ", local.reserved)}."
  }

  precondition {
    condition     = length(local.overlaps) == 0 && length(local.not_inside) == 0
    error_message = "Networks must not overlap each other or the Tailscale range 100.64.0.0/10, and subnets must lie in their VPC/VNet: ${join("; ", concat(local.overlaps, local.not_inside))}."
  }

  precondition {
    condition     = local.managed || (length(local.server_keys) >= 3 && length(local.server_keys) % 2 == 1)
    error_message = "k3s needs an odd number of servers, at least 3, for the etcd quorum."
  }

  precondition {
    condition     = !contains(local.clouds_used, "azure") || length(var.config.project.name_prefix) <= 16
    error_message = "project.name_prefix must have at most 16 characters when Azure is used: the Key Vault name <prefix>-kv-<4 hex> is limited to 24."
  }

  precondition {
    condition     = length(local.small_nodes) == 0
    error_message = "A k3s server or agent needs at least 2 GB of memory; choose a larger machine_type for: ${join(", ", local.small_nodes)}."
  }

  precondition {
    condition     = length(local.gcp_disk_mismatch) == 0
    error_message = "GCP machine type and disk type do not fit (N4, C4, C3 need hyperdisk-*, E2 and N1 need pd-*): ${join(", ", local.gcp_disk_mismatch)}."
  }

  precondition {
    condition     = !local.k8s_no_router
    error_message = "kubernetes.cloud needs clouds.<cloud>.bastion: the cluster API and its nodes are reached through that cloud's Tailscale router."
  }

  precondition {
    condition     = !local.k8s_no_gcp_router
    error_message = "A cluster outside GCP with POSTGRES_BACKEND=cloudsql needs clouds.gcp.bastion: Cloud SQL's private IP is reachable only through the GCP router."
  }

  precondition {
    condition     = length(local.k8s_overlaps) == 0
    error_message = "kubernetes.pod_cidr and kubernetes.service_cidr must not overlap each other, any subnet, the PSA range or 100.64.0.0/10: ${join("; ", local.k8s_overlaps)}."
  }

  precondition {
    condition     = local.apiserver_ok
    error_message = "AKS needs clouds.azure.apiserver_subnet_cidr inside vnet_cidr and outside subnet_cidr."
  }

  precondition {
    condition     = local.eks_pods_ok
    error_message = "EKS needs kubernetes.pod_cidr between /16 and /23 in the same private range as clouds.aws.vpc_cidr: it becomes the second range of the VPC, for nodes and pods."
  }

  precondition {
    condition     = local.eks_services_ok
    error_message = "EKS needs kubernetes.service_cidr between /12 and /24 inside 10.0.0.0/8, 172.16.0.0/12 or 192.168.0.0/16."
  }

  precondition {
    condition     = local.eks_zones_ok
    error_message = "EKS needs at least two zones in clouds.aws.region.<region>.zones: its subnets must lie in two availability zones."
  }

  precondition {
    condition     = !try(var.config.public.enabled, false) || length(local.gcp_agents) > 0
    error_message = "public.enabled needs at least one agent in GCP; the load balancer sends port 443 only to GCP agents."
  }
}
