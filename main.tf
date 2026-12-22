# config.json is the single source of truth. This file only reads it and calls the modules.

locals {
  config = jsondecode(file(startswith(var.config_file, "/") ? var.config_file : "${path.module}/${var.config_file}"))

  name          = local.config.name
  default_cloud = local.config.default_provider
  # the cluster (nodes, load balancers) lives in the default cloud; the database may be in another one (managed_db.cloud)
  cluster_cloud = local.default_cloud
  # engine: k3s on the VMs of `instances`, or managed (GKE, AKS, EKS: node pools of kubernetes.managed)
  kubernetes = local.config.kubernetes
  managed    = local.kubernetes.engine == "managed"
  # the cloud of a managed cluster, null for k3s: what the modules create for it, they create in this cloud only
  managed_cloud = local.managed ? local.cluster_cloud : null

  gcp   = local.config.providers.gcp
  aws   = local.config.providers.aws
  azure = local.config.providers.azure

  my_ip_cidr    = "${chomp(data.http.my_ip.response_body)}/32"
  bastion_cidrs = [for c in local.config.ssh.bastion_from : c == "MY_IP" ? local.my_ip_cidr : c]
  # who may reach the external load balancer (80/443); "MY_IP" = the address of whoever runs terraform apply
  ingress_cidrs = [for c in local.config.load_balancer.external.source_ranges : c == "MY_IP" ? local.my_ip_cidr : c]

  node_tag    = "${local.name}-node"
  bastion_tag = "bastion"
  # nodes behind the external load balancer (by role)
  ingress_tag = "${local.name}-ingress"

  # defaults + the description of a particular VM
  raw_instances = { for name, vm in try(local.config.instances, {}) : name => merge(local.config.defaults, { cloud = local.default_cloud }, vm) }
  # every cloud with a VM or the database gets its network and a bastion
  clouds = distinct(concat(
    [local.default_cloud],
    [for vm in values(local.raw_instances) : vm.cloud],
    local.db.enabled ? [local.db_cloud] : [],
  ))
  raw_bastions = {
    for cloud in local.clouds : "${local.config.bastion.name}-${cloud}" =>
    merge(local.config.defaults, local.config.bastion, { role = "bastion", cloud = cloud })
  }

  # Normalized specs: size / zone / image / disk names -> provider values
  vm_specs = {
    for name, vm in merge(local.raw_instances, local.raw_bastions) : name => {
      cloud        = vm.cloud
      role         = vm.role
      zone         = local.config.providers[vm.cloud].zones[vm.az]
      machine_type = local.config.providers[vm.cloud].sizes[vm.size]
      # Azure names an image by three fields: joined into one string, as GCP and AWS have it
      image = try(
        join(":", [for k in ["publisher", "offer", "sku"] : local.config.providers[vm.cloud].images[vm.os][k]]),
        local.config.providers[vm.cloud].images[vm.os],
      )
      disk_size_gb = vm.disk_size_gb
      disk_type    = local.config.providers[vm.cloud].disk_types[vm.disk_type]
      subnet       = vm.subnet
      public_ip    = vm.subnet == "public"
      secure_boot  = vm.secure_boot
      tags = (
        vm.role == "bastion" ? [local.bastion_tag] :
        vm.role == local.config.load_balancer.external.role ? [local.node_tag, local.ingress_tag] : [local.node_tag]
      )
    }
  }

  instances = { for name, vm in local.vm_specs : name => vm if vm.role != "bastion" }
  bastions  = { for name, vm in local.vm_specs : name => vm if vm.role == "bastion" }

  # node pools of a managed cluster, normalized as vm_specs; null = a key that is not in providers.<cloud> (checked in
  # modules/kubernetes/<cloud>). disk_type is optional, as in the VMs: defaults.disk_type
  node_pools = {
    for name, pool in try(local.kubernetes.managed.node_pools, {}) : name => merge(pool, {
      machine_type   = try(local.config.providers[local.cluster_cloud].sizes[pool.size], null)
      zones          = [for az in try(pool.zones, []) : try(local.config.providers[local.cluster_cloud].zones[az], null)]
      nodes_per_zone = try(pool.nodes_per_zone, null)
      disk_type      = try(local.config.providers[local.cluster_cloud].disk_types[try(coalesce(pool.disk_type), local.config.defaults.disk_type)], null)
    }) if local.managed
  }

  # When the cloud may upgrade a managed cluster: { days, start_utc, duration_hours }; null = whenever the cloud decides.
  # Checked in outputs.tf; an invalid one goes no further, so that the only error is the one of the check
  maintenance_window = try(local.kubernetes.managed.maintenance_window, null)
  maintenance_window_valid = local.maintenance_window == null || try(
    length(setsubtract(keys(local.maintenance_window), ["days", "start_utc", "duration_hours"])) == 0
    && length(local.maintenance_window.days) > 0
    && length(distinct(local.maintenance_window.days)) == length(local.maintenance_window.days)
    && length(setsubtract(local.maintenance_window.days, ["mon", "tue", "wed", "thu", "fri", "sat", "sun"])) == 0
    && can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", local.maintenance_window.start_utc))
    && floor(local.maintenance_window.duration_hours) == local.maintenance_window.duration_hours
    && local.maintenance_window.duration_hours >= 4
    && local.maintenance_window.duration_hours <= 24,
    false
  )

  # Addresses of the cluster, whatever the engine: DNS and the outputs take them from here only
  api_address     = local.managed ? try(module.kubernetes.cluster.api_address, null) : module.loadbalancing.api_address
  ingress_address = local.managed ? try(module.kubernetes.cluster.ingress_address, null) : module.loadbalancing.ingress_address

  db = local.config.managed_db
  # the database in another cloud than the cluster: the nodes reach it through the bastions (Tailscale), see below
  db_cloud  = try(local.db.cloud, local.default_cloud)
  db_remote = local.db.enabled && local.db_cloud != local.cluster_cloud
  db_port   = 5432
  # who may connect to it: the nodes (a remote cluster comes as the bastion, which source-NATs it) and the bastion, so that the
  # tailnet reaches the database as it does in GCP, where no firewall rule is in the way of Cloud SQL
  db_client_tags = local.db_remote ? [local.bastion_tag] : [local.node_tag, local.bastion_tag]
  # Azure: the static address of the private endpoint of the server (in the private subnet), written into db-url
  db_private_ip = try(local.db.private_ip, cidrhost(local.config.providers.azure.subnets.private.cidr, 200), null)
  # where the database answers: Cloud SQL in the range of Private Service Access, RDS and the Azure endpoint in the VPC
  db_cidrs = !local.db.enabled ? [] : (
    local.db_cloud == "gcp" ? [local.db.peering_cidr] :
    local.db_cloud == "azure" ? ["${local.db_private_ip}/32"] :
    [local.config.providers[local.db_cloud].cidr]
  )

  # Tailscale: what the bastion of each cloud advertises (its VPC; the GCP bastion also the Cloud SQL range). A remote
  # database: the private subnet of the cluster sends db_cidrs to the bastion of the cluster (routes module), that one
  # into the tailnet, the bastion of the database cloud source-NATs it into its VPC.
  bastion_routes = {
    for cloud in local.clouds : cloud => concat(
      [local.config.providers[cloud].cidr],
      local.db.enabled && cloud == "gcp" && local.db_cloud == "gcp" ? [local.db.peering_cidr] : [],
    )
  }
  cluster_bastion = "${local.config.bastion.name}-${local.cluster_cloud}"

  # pods and services of the cluster: must not overlap any network the nodes route to
  cluster_cidrs = [local.kubernetes.pod_cidr, local.kubernetes.service_cidr]
  all_cidrs     = concat(flatten(values(local.bastion_routes)), local.cluster_cidrs)
  # two CIDRs overlap when their network addresses at the shorter prefix are equal (no cidrcontains in Terraform)
  cidr_overlaps = flatten([
    for i, a in local.all_cidrs : [
      for j, b in local.all_cidrs : [a, b]
      if i < j && cidrhost("${split("/", a)[0]}/${min(tonumber(split("/", a)[1]), tonumber(split("/", b)[1]))}", 0) == cidrhost("${split("/", b)[0]}/${min(tonumber(split("/", a)[1]), tonumber(split("/", b)[1]))}", 0)
    ]
  ])

  # Secret Manager (GCP) holds the secrets of a cluster in any cloud; `cluster: true` = read by External Secrets
  cluster_secrets = [for name, s in local.config.secrets : name if s.cluster]
  rabbitmq_user   = "osm"

  # Workload Identity Federation: the pool is google_iam_workload_identity_pool.clusters (below). The OIDC provider of the
  # cluster: managed = google_iam_workload_identity_pool_provider.cluster (below), k3s = Ansible (ian.main.k3s, tasks_from:
  # wif), as its public keys appear only after the installation. IAM is granted to the ServiceAccounts of the cluster
  # (pool-wide subjects), so it does not wait for the provider.
  wif_pool      = google_iam_workload_identity_pool.clusters.workload_identity_pool_id
  wif_provider  = "${local.name}-${local.cluster_cloud}"
  wif_principal = "principal://iam.googleapis.com/projects/${data.google_project.current.number}/locations/global/workloadIdentityPools/${local.wif_pool}/subject"
  # the ServiceAccounts of the ansible role platform: external-secrets/gsm-reader (secrets), osm/gar-puller (images)
  wif_secrets_subject = "system:serviceaccount:external-secrets:gsm-reader"
  wif_images_subject  = "system:serviceaccount:osm:gar-puller"
  # the Artifact Registry repository of the application images (charts/osm), in the region of the GCP provider
  repository = "osm"
}

provider "google" {
  project = local.gcp.project_id
  region  = local.gcp.region
}

provider "azurerm" {
  subscription_id = local.azure.subscription_id

  features {}
}

# Configured even when no VM is in AWS: then with placeholder credentials, so that no AWS login is needed
provider "aws" {
  region = local.aws.region

  access_key                  = contains(local.clouds, "aws") ? null : "unused"
  secret_key                  = contains(local.clouds, "aws") ? null : "unused"
  skip_credentials_validation = !contains(local.clouds, "aws")
  skip_requesting_account_id  = !contains(local.clouds, "aws")
  skip_metadata_api_check     = true

  # the role bootstrap/bootstrap.sh creates for Terraform (TF_VAR_aws_role_arn in terraform.env); without it: your own credentials
  dynamic "assume_role" {
    for_each = contains(local.clouds, "aws") && var.aws_role_arn != null ? [var.aws_role_arn] : []

    content {
      role_arn     = assume_role.value
      session_name = "${local.name}-terraform"
    }
  }

  default_tags {
    tags = { project = local.name }
  }
}

# Only used when cloudflare_api_token is set (module "dns")
provider "cloudflare" {
  api_token = var.cloudflare_api_token
}

# Only used when the OAuth client is set (module "tailscale"); the placeholders keep the provider quiet otherwise
provider "tailscale" {
  oauth_client_id     = coalesce(var.tailscale_oauth_client_id, "unused")
  oauth_client_secret = coalesce(var.tailscale_oauth_client_secret, "unused")
}

data "google_project" "current" {
  project_id = local.gcp.project_id
}

# user public ip
data "http" "my_ip" {
  url = "https://checkip.amazonaws.com"
}

module "iam" {
  source = "./modules/iam"

  clouds          = local.clouds
  name            = local.name
  project_id      = local.gcp.project_id
  instances       = local.instances
  roles           = local.config.iam.roles
  ssh_user        = local.config.ssh.user
  public_key_path = local.config.ssh.public_key
  managed_cloud   = local.managed_cloud
  networks        = module.network.networks
}

module "network" {
  source = "./modules/network"

  clouds        = local.clouds
  name          = local.name
  gcp           = local.gcp
  aws           = local.aws
  azure         = local.azure
  managed_cloud = local.managed_cloud
  pod_cidr      = local.managed_cloud == "gcp" ? local.kubernetes.pod_cidr : null
  service_cidr  = local.managed_cloud == "gcp" ? local.kubernetes.service_cidr : null
}

module "routes" {
  source = "./modules/routes"

  clouds     = local.clouds
  name       = local.name
  gcp_region = local.gcp.region
  networks   = module.network.networks

  # a remote database: its addresses through the bastion of the cluster
  forward = {
    cloud  = local.cluster_cloud
    cidrs  = local.db_remote ? local.db_cidrs : []
    ip     = local.db_remote ? module.bastion.bastions[local.cluster_bastion].private_ip : null
    nic_id = local.db_remote ? module.bastion.bastions[local.cluster_bastion].nic_id : null # AWS
  }
}

module "firewall" {
  source = "./modules/firewall"

  clouds            = local.clouds
  name              = local.name
  managed           = local.managed
  managed_cloud     = local.managed_cloud
  pod_cidr          = local.kubernetes.pod_cidr
  networks          = module.network.networks
  bastion_cidrs     = local.bastion_cidrs
  bastion_ports     = local.kubernetes.k3s.bastion_ports
  cluster_tcp_ports = local.kubernetes.k3s.cluster_ports.tcp
  cluster_udp_ports = local.kubernetes.k3s.cluster_ports.udp
  lb_ports          = local.config.load_balancer.internal.ports
  health_check_ports = [for p in distinct([
    local.config.load_balancer.internal.health_check_port,
    local.config.load_balancer.external.health_check_port,
  ]) : tostring(p)]
  ingress_tag           = local.ingress_tag
  ingress_ports         = local.config.load_balancer.external.ports
  ingress_source_ranges = local.ingress_cidrs
  node_tag              = local.node_tag
  bastion_tag           = local.bastion_tag

  # the database: who may connect, in its cloud, and, in the cloud of the cluster, the nodes to the bastion for a remote one
  database = {
    enabled = local.db.enabled
    cloud   = local.db_cloud
    cidrs   = local.db_cidrs
    port    = local.db_port
    clients = local.db_client_tags
    forward = local.db_remote ? { cloud = local.cluster_cloud, cidrs = local.db_cidrs } : null
  }
}

module "instances" {
  source = "./modules/instances"

  clouds          = local.clouds
  name            = local.name
  instances       = local.instances
  networks        = module.network.networks
  security_groups = module.firewall.security_groups
  access          = module.iam.access

  service_accounts  = module.iam.service_accounts
  instance_profiles = module.iam.instance_profiles

  application_security_groups = module.firewall.application_security_groups
}

module "bastion" {
  source = "./modules/bastion"

  name            = local.name
  bastions        = local.bastions
  networks        = module.network.networks
  security_groups = module.firewall.security_groups
  access          = module.iam.access

  application_security_groups = module.firewall.application_security_groups
}

# The managed cluster with its node pools and the static address of its ingress; nothing for k3s
module "kubernetes" {
  source = "./modules/kubernetes"

  clouds     = local.managed ? [local.cluster_cloud] : []
  name       = local.name
  project_id = local.gcp.project_id
  gcp_region = local.gcp.region
  aws_region = local.aws.region
  networks   = module.network.networks
  settings = local.managed ? {
    # one([...]), not a conditional: its null would keep the type of the incomplete object
    maintenance_window  = one([for w in [local.maintenance_window] : w if local.maintenance_window_valid])
    deletion_protection = local.kubernetes.managed.deletion_protection
  } : null
  # the API is private: from the tailnet through the bastion, which source-NATs
  authorized_cidrs = { (local.cluster_bastion) = "${module.bastion.bastions[local.cluster_bastion].private_ip}/32" }

  node_pools   = local.node_pools
  node_tags    = [local.node_tag, local.ingress_tag]
  secure_boot  = local.config.defaults.secure_boot
  pod_cidr     = local.kubernetes.pod_cidr
  service_cidr = local.kubernetes.service_cidr
  # a missing or wrong key: false here, the check in outputs.tf stops the plan
  container_metrics = try(local.config.monitoring.cloud.container_metrics == true, false)

  azure = local.managed_cloud == "azure" ? {
    subnet_id    = module.routes.azure_private_subnet_id
    node_asg_ids = [module.firewall.application_security_groups[local.node_tag]]
    identity     = module.iam.cluster_identity
  } : null

  # one([...]), not a conditional: without EKS eks_roles is a null of another object type, which a conditional cannot convert
  aws = one([for cloud in [local.managed_cloud] : {
    zones                  = values(local.aws.zones)
    subnet_ids             = module.routes.aws_private_subnet_ids
    api_security_group_id  = module.firewall.aws_api_security_group_id
    node_security_group_id = module.firewall.security_groups[local.node_tag]
    roles                  = module.iam.eks_roles
  } if cloud == "aws"])
}

# The load balancers of k3s. A managed cluster has none here: its API has an address of its own, the one of the ingress is
# created by the Service of Traefik (clouds = [], not count: the addresses in the state stay the same)
module "loadbalancing" {
  source = "./modules/loadbalancing"

  clouds     = local.managed ? [] : [local.cluster_cloud]
  name       = local.name
  gcp_region = local.gcp.region
  networks   = module.network.networks
  internal   = local.config.load_balancer.internal
  external   = local.config.load_balancer.external

  # names, zones and roles from config.json (known at plan time), the instance itself from the instances module
  servers = {
    for name, vm in local.instances : name => {
      zone      = vm.zone
      role      = vm.role
      self_link = module.instances.instances[name].self_link
      nic_id    = try(module.instances.instances[name].nic_id, null) # Azure
    }
  }
}

# Records of dns.domains -> the external load balancer. Needs cloudflare_api_token (Zone:Zone:Read, Zone:DNS:Edit)
module "dns" {
  source = "./modules/dns"
  count  = var.cloudflare_api_token != null ? 1 : 0

  zone    = local.config.dns.zone
  domains = local.config.dns.domains
  address = local.ingress_address
}

# Checked before the database: an incomplete managed_db.cloud would otherwise fail inside a provider with a less clear message
resource "terraform_data" "database_cloud" {
  input = local.db.enabled ? local.db_cloud : null

  lifecycle {
    precondition {
      condition = !local.db.enabled || (
        contains(keys(local.config.providers), local.db_cloud)
        && can(local.config.providers[local.db_cloud].zones[local.config.bastion.az])
        && can(local.config.providers[local.db_cloud].sizes[local.config.bastion.size])
        && can(local.config.providers[local.db_cloud].zones[local.db.az])
        && can(local.config.providers[local.db_cloud].db_sizes[local.db.size])
      )
      error_message = "managed_db.cloud: a key of providers with zones.<bastion.az>, sizes.<bastion.size> (its bastion), zones.<managed_db.az> and db_sizes.<managed_db.size>."
    }
  }
}

module "database" {
  source     = "./modules/database"
  depends_on = [terraform_data.database_cloud]

  cloud      = local.db_cloud
  name       = local.name
  gcp_region = local.gcp.region
  networks   = module.network.networks
  # AWS
  client_security_groups = local.db_cloud == "aws" ? { for tag in local.db_client_tags : tag => module.firewall.security_groups[tag] } : {}
  private_ip             = local.db_private_ip # Azure

  enabled = local.db.enabled
  settings = {
    version             = local.db.version
    tier                = try(local.config.providers[local.db_cloud].db_sizes[local.db.size], "")
    zone                = try(local.config.providers[local.db_cloud].zones[local.db.az], "")
    ha                  = local.db.ha
    backups             = local.db.backups
    disk_size_gb        = local.db.disk_size_gb
    database            = local.db.database
    user                = local.db.user
    peering_cidr        = local.db.peering_cidr
    deletion_protection = local.db.deletion_protection
  }
}

# no special characters: the password is part of rabbitmq-url
resource "random_password" "rabbitmq" {
  length  = 32
  special = false
}

# Every secret of config.json `secrets`; those without a value here stay empty, to be filled by hand.
# `terraform destroy` deletes them too: rabbitmq-* get new values on the next apply (with a new RabbitMQ volume).
module "secrets" {
  source = "./modules/secrets/gcp"

  name       = local.name
  project_id = local.gcp.project_id
  region     = local.gcp.region
  names      = keys(local.config.secrets)
  values = merge(
    var.cloudflare_api_token != null ? { "cloudflare-api-token" = var.cloudflare_api_token } : {},
    {
      "rabbitmq-user"     = local.rabbitmq_user
      "rabbitmq-password" = random_password.rabbitmq.result
      "rabbitmq-url"      = "amqp://${local.rabbitmq_user}:${random_password.rabbitmq.result}@osm-rabbitmq:5672"
    },
    # the database of this deployment
    local.db.enabled ? {
      "db-password" = module.database.password
      "db-url"      = module.database.database_url
    } : {},
  )
}

# The Workload Identity pool of the cluster. A deleted pool or provider keeps its id for about 30 days, and the id of the
# provider is fixed (<name>-<cloud>): another engine or cloud, or an apply after a destroy, gets a new pool.
resource "random_id" "wif_pool" {
  byte_length = 2
  keepers = {
    engine = local.kubernetes.engine
    cloud  = local.cluster_cloud
  }
}

resource "google_iam_workload_identity_pool" "clusters" {
  project                   = local.gcp.project_id
  workload_identity_pool_id = "${local.name}-clusters-${random_id.wif_pool.hex}"
  display_name              = "${local.name} clusters"
}

# The OIDC provider of a managed cluster: GCP reads the public keys at the issuer (the cloud rotates them, so no jwks_json).
# For k3s Ansible creates it, with the same id.
resource "google_iam_workload_identity_pool_provider" "cluster" {
  count = local.managed ? 1 : 0

  project                            = local.gcp.project_id
  workload_identity_pool_id          = local.wif_pool
  workload_identity_pool_provider_id = local.wif_provider
  display_name                       = local.wif_provider
  attribute_mapping                  = { "google.subject" = "assertion.sub" }

  oidc {
    issuer_uri = module.kubernetes.cluster.issuer
  }
}

# The cluster reads the secrets marked `cluster` (External Secrets, ServiceAccount external-secrets/gsm-reader)
resource "google_secret_manager_secret_iam_member" "cluster" {
  for_each = toset(local.cluster_secrets)

  project   = local.gcp.project_id
  secret_id = module.secrets.secret_ids[each.key]
  role      = "roles/secretmanager.secretAccessor"
  member    = "${local.wif_principal}/${local.wif_secrets_subject}"
}

# ... and pulls the images (pull secret osm/gar-pull, ServiceAccount osm/gar-puller)
resource "google_artifact_registry_repository_iam_member" "cluster" {
  project    = local.gcp.project_id
  location   = local.gcp.region
  repository = local.repository
  role       = "roles/artifactregistry.reader"
  member     = "${local.wif_principal}/${local.wif_images_subject}"
}

# Auth key and policy of the tailnet the bastions join. Needs the OAuth client (scopes auth_keys, policy_file)
module "tailscale" {
  source = "./modules/tailscale"
  count  = var.tailscale_oauth_client_id != null ? 1 : 0

  name       = local.name
  tag        = local.config.tailscale.tag
  routes     = distinct(flatten(values(local.bastion_routes)))
  manage_acl = local.config.tailscale.manage_acl
  # a remote database: the VPC of the cluster (forwarded by its bastion) may reach it through the tailnet
  subnet_grants = local.db_remote ? [{
    src = [local.config.providers[local.cluster_cloud].cidr]
    dst = local.db_cidrs
    ip  = ["tcp:${local.db_port}"]
  }] : []
  expiry_days = local.config.tailscale.key_expiry_days
}

# Monitoring in the clouds (config.json monitoring). GCP: alerts on the 5xx share of nginx in osm-frontend (logs of the Ops
# Agent) and on the disk of Cloud SQL
module "monitoring" {
  source = "./modules/monitoring"

  # the cluster: GCP with either engine (the nginx alert is for k3s), another cloud only with a managed cluster; and the database
  clouds = distinct(concat(
    local.cluster_cloud == "gcp" || local.managed ? [local.cluster_cloud] : [],
    local.db.enabled ? [local.db_cloud] : [],
  ))
  name                = local.name
  project_id          = local.gcp.project_id
  notification_emails = local.config.monitoring.notification_emails
  # the nginx alert needs the Ops Agent on the workers (k3s in GCP), the disk alert Cloud SQL
  alerts = merge(local.config.monitoring.alerts, {
    nginx_5xx_share = merge(local.config.monitoring.alerts.nginx_5xx_share, {
      enabled = local.config.monitoring.alerts.nginx_5xx_share.enabled && local.cluster_cloud == "gcp" && !local.managed
    })
  })
  database_enabled  = local.db.enabled && local.db_cloud == "gcp"
  database_instance = module.database.instance_name

  # monitoring.cloud: the metrics of the containers and our dashboard, about the cluster only, a managed one (k3s has no metrics
  # of the cloud); a wrong key: the check in outputs.tf
  networks          = module.network.networks
  managed_cloud     = local.managed_cloud
  cluster           = local.managed ? { for k in ["id", "name", "location"] : k => module.kubernetes.cluster[k] } : null
  dashboards        = try(local.config.monitoring.cloud.dashboards == true, false)
  container_metrics = try(local.config.monitoring.cloud.container_metrics == true, false)
}

# the GCP alerts were the module itself (with count) before it had a submodule per cloud
moved {
  from = module.monitoring[0]
  to   = module.monitoring.module.gcp[0]
}
