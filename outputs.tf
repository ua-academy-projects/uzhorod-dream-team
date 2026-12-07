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

  precondition {
    condition     = alltrue([for c in local.clouds : contains(["gcp", "aws"], c)])
    error_message = "Only the clouds gcp and aws are supported."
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

  precondition {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", local.config.tls.email))
    error_message = "tls.email: the address of the Let's Encrypt ACME account."
  }

  precondition {
    condition     = alltrue([for vm in values(local.instances) : contains(["k3s-control-plane", "k3s-worker-node"], vm.role)])
    error_message = "Only role = k3s-control-plane or k3s-worker-node is supported."
  }

  precondition {
    condition     = length([for vm in values(local.instances) : vm if vm.role == "k3s-control-plane"]) % 2 == 1
    error_message = "Embedded etcd needs an odd number of control-plane nodes."
  }

  precondition {
    condition     = try(local.instances[local.config.k3s.first_server].role == "k3s-control-plane", false)
    error_message = "k3s.first_server must be a key of instances with role = k3s-control-plane."
  }

  precondition {
    condition = alltrue(flatten([
      for grants in values(local.config.iam.roles) : [
        for role in concat(try(grants.project, []), try(grants.artifacts, []), try(grants.secrets, [])) :
        can(regex("^(roles|projects/[^/]+/roles|organizations/[^/]+/roles)/", role))
      ]
    ]))
    error_message = "iam.roles: full role names are required, e.g. roles/logging.logWriter."
  }

  precondition {
    condition = alltrue([
      for lb in values(local.config.load_balancer) :
      length([for vm in values(local.instances) : vm if vm.role == lb.role]) > 0
    ])
    error_message = "load_balancer.internal.role and load_balancer.external.role must match the role of some instances."
  }

  precondition {
    condition     = alltrue([for name in keys(local.secret_values) : contains(local.config.secrets, name)])
    error_message = "A secret with a value must be in config.json secrets."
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
  description = "Address of the k8s API (internal LB): an IP in GCP, a DNS name in AWS. Ansible adds it to tls-san and the kubeconfig; from your machine through Tailscale"
  value       = module.loadbalancing.api_address
}

output "ingress_address" {
  description = "Address of the external load balancer (ingress): an IP in GCP, a DNS name in AWS"
  value       = module.loadbalancing.ingress_address
}

output "api_endpoint" {
  value = "https://${module.loadbalancing.api_address}:6443"
}

output "tailscale_routes" {
  description = "Routes the bastions advertise in the tailnet"
  value       = [for cloud in local.clouds : local.config.providers[cloud].cidr]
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
