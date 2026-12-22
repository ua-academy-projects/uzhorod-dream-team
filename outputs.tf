output "access" {
  description = "How Ansible reaches the nodes: through the bastion of their cloud"
  value = {
    for name, b in module.bastion.bastions : b.cloud => {
      user         = local.config.ssh.user
      bastion_name = name
      bastion_ip   = b.public_ip
    }
  }

  # config.json checks
  precondition {
    condition     = !contains(local.bastion_cidrs, "0.0.0.0/0")
    error_message = "ssh.bastion_from must not contain 0.0.0.0/0."
  }

  # the id of the Workload Identity pool, <name>-clusters-<4 hex>: up to 32 characters, "gcp-" is reserved by Google.
  # The id is unknown until apply, so the provider cannot check it in the plan
  precondition {
    condition     = length(local.name) <= 18 && !startswith(local.name, "gcp-")
    error_message = "name: up to 18 characters and not starting with gcp- (the id of the Workload Identity pool is <name>-clusters-<hex>, 32 characters at most)."
  }

  precondition {
    condition     = contains(["k3s", "managed"], local.kubernetes.engine)
    error_message = "kubernetes.engine: k3s or managed."
  }

  precondition {
    condition     = !local.managed || contains(["gcp", "azure", "aws"], local.cluster_cloud)
    error_message = "kubernetes.engine = managed: default_provider must be gcp, azure or aws."
  }

  precondition {
    condition     = !local.managed || length([for vm in values(local.instances) : vm if contains(["k3s-control-plane", "k3s-worker-node"], vm.role)]) == 0
    error_message = "kubernetes.engine = managed: the nodes are kubernetes.managed.node_pools, remove the k3s-control-plane and k3s-worker-node VMs from instances."
  }

  precondition {
    condition     = var.tailscale_oauth_client_id != null
    error_message = "tailscale_oauth_client_id (terraform.tfvars) is required: the API of the cluster is private, Ansible and kubectl reach it only through Tailscale."
  }

  # a key of an older schema, or a typo, would otherwise be ignored in silence
  precondition {
    condition = !local.managed || try(
      length(setsubtract(keys(local.kubernetes.managed), ["version", "maintenance_window", "deletion_protection", "node_pools"])) == 0
      && alltrue([
        for pool in values(local.kubernetes.managed.node_pools) :
        length(setsubtract(keys(pool), ["size", "zones", "nodes_per_zone", "disk_size_gb", "disk_type"])) == 0
      ]), false
    )
    error_message = "kubernetes.managed: unknown keys. Allowed: version, maintenance_window, deletion_protection, node_pools.<name>.{size, zones, nodes_per_zone, disk_size_gb, disk_type}. Gone: zone (the zones are those of the pools), release_channel (now version = auto), node_pools.*.count (now nodes_per_zone), node_pools.*.role (Terraform makes the account of the nodes), traefik_version (now an entry of kubernetes.helm_charts)."
  }

  # the strictest of the clouds (AKS), so that a config moves between them as it is
  precondition {
    condition     = alltrue([for name in keys(local.node_pools) : can(regex("^[a-z][a-z0-9]{0,11}$", name))])
    error_message = "kubernetes.managed.node_pools: the name of a pool is 1 to 12 lowercase letters and digits, starting with a letter."
  }

  # here, not in the submodule: there a disk_type that is not set looks the same as a wrong one
  precondition {
    condition     = !local.managed || local.cluster_cloud != "azure" || alltrue([for pool in values(try(local.kubernetes.managed.node_pools, {})) : try(pool.disk_type, null) == null])
    error_message = "kubernetes.managed.node_pools.*.disk_type: AKS has no choice of the disk type of the nodes, remove it."
  }

  precondition {
    condition     = !local.managed || try(local.kubernetes.managed.version == "auto", false)
    error_message = "kubernetes.managed.version: only \"auto\" (the cloud upgrades the cluster by itself), anything else is not supported yet."
  }

  precondition {
    condition     = !local.managed || local.maintenance_window_valid
    error_message = "kubernetes.managed.maintenance_window: null (the cloud decides) or { days = some of mon, tue, wed, thu, fri, sat, sun, without repeats; start_utc = HH:MM; duration_hours = a whole number from 4 to 24 }."
  }

  precondition {
    condition     = alltrue([for vm in values(local.instances) : vm.cloud == local.cluster_cloud])
    error_message = "The cluster lives in default_provider: every instance must be there (cloud unset or = default_provider)."
  }

  precondition {
    condition     = contains(["staging", "prod"], local.config.tls.issuer)
    error_message = "tls.issuer: staging or prod."
  }

  precondition {
    condition     = alltrue([for a in values(local.config.monitoring.alerts) : a.threshold > 0 && a.threshold < 1])
    error_message = "monitoring.alerts.*.threshold: a share between 0 and 1 (0.05 = 5%)."
  }

  # both keys required, so that an older config does not pass in silence; == true / false: no string "true"
  precondition {
    condition = try(
      length(setsubtract(keys(local.config.monitoring.cloud), ["container_metrics", "dashboards"])) == 0
      && length(setsubtract(["container_metrics", "dashboards"], keys(local.config.monitoring.cloud))) == 0
      && alltrue([for v in values(local.config.monitoring.cloud) : v == true || v == false]), false
    )
    error_message = "monitoring.cloud: exactly { container_metrics = true or false (the paid metrics of the containers: GKE kube state and cAdvisor/Kubelet with Managed Prometheus, AKS managed Prometheus, EKS Container Insights), dashboards = true or false (our dashboard in the console of the cloud) }."
  }

  precondition {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", local.config.tls.email))
    error_message = "tls.email: the address of the Let's Encrypt ACME account."
  }

  precondition {
    condition     = alltrue([for vm in values(local.instances) : contains(["k3s-control-plane", "k3s-worker-node"], vm.role)])
    error_message = "Only role = k3s-control-plane or k3s-worker-node is supported."
  }

  precondition {
    condition     = local.managed || length([for vm in values(local.instances) : vm if vm.role == "k3s-control-plane"]) % 2 == 1
    error_message = "Embedded etcd needs an odd number of control-plane nodes."
  }

  precondition {
    condition     = local.managed || try(local.instances[local.kubernetes.k3s.first_server].role == "k3s-control-plane", false)
    error_message = "kubernetes.k3s.first_server must be a key of instances with role = k3s-control-plane."
  }

  precondition {
    condition = alltrue(flatten([
      for grants in values(local.config.iam.roles) : [
        for role in try(grants.project, []) :
        can(regex("^(roles|projects/[^/]+/roles|organizations/[^/]+/roles)/", role))
      ]
    ]))
    error_message = "iam.roles: full role names are required, e.g. roles/logging.logWriter."
  }

  precondition {
    condition = local.managed || alltrue([
      for lb in values(local.config.load_balancer) :
      length([for vm in values(local.instances) : vm if vm.role == lb.role]) > 0
    ])
    error_message = "load_balancer.internal.role and load_balancer.external.role must match the role of some instances."
  }

  precondition {
    condition = alltrue(flatten([
      for grants in values(local.config.iam.roles) : [
        for role in try(grants.project, []) : !can(regex("^roles/(owner|editor|viewer|storage[.]|secretmanager[.]|artifactregistry[.])", role))
      ]
    ]))
    error_message = "iam.roles.*.project: no role on the bucket (the state, with the secrets, is there), the secrets or the images: the cluster reads them through Workload Identity Federation, the VM account is reachable by every pod."
  }

  precondition {
    condition = alltrue(flatten([
      for grants in values(local.config.iam.roles) : [
        for role in try(grants.project, []) : !startswith(role, "roles/container.")
      ]
    ]))
    error_message = "iam.roles.*.project: no roles/container.*. iam.roles is for the VMs of instances only, and the VM account is reachable by every pod; the nodes of a managed cluster have an account of their own (modules/kubernetes), without configuration."
  }

  precondition {
    condition     = alltrue([for grants in values(local.config.iam.roles) : length(setsubtract(keys(grants), ["project", "aws_policies"])) == 0])
    error_message = "iam.roles.*: only `project` (GCP) and `aws_policies` (AWS); `artifacts` and `secrets` are gone, the cluster uses Workload Identity Federation."
  }

  precondition {
    condition     = length(local.cidr_overlaps) == 0
    error_message = "Overlapping networks (providers.<cloud>.cidr of the clouds in use, managed_db.peering_cidr, pods and services of the cluster ${join(" and ", local.cluster_cidrs)}): ${join(", ", [for i in range(0, length(local.cidr_overlaps), 2) : "${local.cidr_overlaps[i]} and ${local.cidr_overlaps[i + 1]}"])}."
  }

  precondition {
    condition = !(local.db.enabled && local.db_cloud == "azure") || (
      can(cidrhost("${local.db_private_ip}/32", 0))
      && cidrhost("${local.db_private_ip}/${split("/", local.azure.subnets.private.cidr)[1]}", 0) == cidrhost(local.azure.subnets.private.cidr, 0)
      && (local.cluster_cloud != "azure" || local.db_private_ip != local.config.load_balancer.internal.address)
    )
    error_message = "managed_db.private_ip (Azure, default: host 200 of the private subnet) must be in providers.azure.subnets.private and not the address of the internal load balancer."
  }
}

output "cluster_cloud" {
  value = local.cluster_cloud
}

output "networks" {
  description = "Networks of the clouds: GCP VPC / AWS VPC"
  value       = { for cloud, n in module.network.networks : cloud => n.id if n != null }
}

output "server_private_ips" {
  value = { for name, vm in module.instances.instances : name => vm.private_ip }
}

output "bastion_ips" {
  value = { for name, b in module.bastion.bastions : name => b.public_ip }
}

output "api_address" {
  description = "Private address of the k8s API; from your machine through Tailscale. k3s: the internal LB (an IP in GCP, a DNS name in AWS), Ansible adds it to tls-san and the kubeconfig; managed: the endpoint of the cluster"
  value       = local.api_address
}

output "ingress_address" {
  description = "Address of the external load balancer (ingress): an IP in GCP, a DNS name in AWS. Managed: a static IP for the Service of Traefik"
  value       = local.ingress_address
}

output "api_endpoint" {
  value = try("https://${local.api_address}${local.managed ? "" : ":6443"}", null)
}

output "managed_cluster" {
  description = "Managed cluster: { name, location (region), issuer (OIDC), ingress_address_name (static IP, for the Service of Traefik) } (null for k3s)"
  value       = try({ for k in ["name", "location", "issuer", "ingress_address_name"] : k => module.kubernetes.cluster[k] }, null)
}

output "ingress_cidrs" {
  description = "Managed cluster: load_balancer.external.source_ranges with MY_IP resolved, for loadBalancerSourceRanges of Traefik (null for k3s: there it is a firewall rule)"
  value       = local.managed ? local.ingress_cidrs : null
}

output "tailscale_routes" {
  description = "Routes the bastions advertise in the tailnet"
  value       = distinct(flatten(values(local.bastion_routes)))
}

output "bastion_routes" {
  description = "Cloud => routes its bastion advertises (ansible role ian.main.bastion)"
  value       = local.bastion_routes
}

output "database_cloud" {
  description = "Cloud of the managed database (null without one); in another cloud than the cluster it is reached through the bastions"
  value       = local.db.enabled ? local.db_cloud : null
}

output "tailscale_authkey" {
  description = "Auth key of the bastions (null without tailscale_oauth_client_id)"
  value       = try(module.tailscale[0].authkey, null)
  sensitive   = true
}

output "managed_db" {
  description = "Address of the managed database (null when managed_db.enabled = false)"
  value       = module.database.connection
}

output "managed_db_password" {
  value     = module.database.password
  sensitive = true
}

output "wif_pool" {
  description = "Workload Identity pool of the cluster: <name>-clusters-<hex>, a new one for another engine or cloud"
  value       = local.wif_pool
}

output "wif_provider" {
  description = "OIDC provider of this cluster in the pool (managed: created by Terraform; k3s: by Ansible, ian.main.k3s, tasks_from: wif)"
  value       = local.wif_provider
}

output "wif_audience" {
  description = "Audience External Secrets asks tokens for (the ClusterSecretStore and gar-pull of the ansible role platform). Known before the provider exists."
  value       = "//iam.googleapis.com/projects/${data.google_project.current.number}/locations/global/workloadIdentityPools/${local.wif_pool}/providers/${local.wif_provider}"
}
