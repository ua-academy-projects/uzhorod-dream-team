# config.json is the single source of truth. This file only reads it and calls the modules.

locals {
  config = jsondecode(file("${path.module}/config.json"))

  name          = local.config.name
  default_cloud = local.config.default_provider
  # the cluster (nodes, load balancers, secrets, database) lives in the default cloud
  cluster_cloud = local.default_cloud
  gcp           = local.config.providers.gcp
  aws           = local.config.providers.aws

  my_ip_cidr    = "${chomp(data.http.my_ip.response_body)}/32"
  bastion_cidrs = [for c in local.config.ssh.bastion_from : c == "MY_IP" ? local.my_ip_cidr : c]
  # who may reach the external load balancer (80/443); "MY_IP" = the address of whoever runs tofu apply
  ingress_cidrs = [for c in local.config.load_balancer.external.source_ranges : c == "MY_IP" ? local.my_ip_cidr : c]

  node_tag    = "${local.name}-node"
  bastion_tag = "bastion"
  # nodes behind the external load balancer (by role)
  ingress_tag = "${local.name}-ingress"

  # defaults + the description of a particular VM
  raw_instances = { for name, vm in local.config.instances : name => merge(local.config.defaults, { cloud = local.default_cloud }, vm) }
  # every cloud with a VM gets its network and a bastion
  clouds = distinct(concat([local.default_cloud], [for vm in values(local.raw_instances) : vm.cloud]))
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
      image        = local.config.providers[vm.cloud].images[vm.os]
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

  db = local.config.managed_db

  # Values of the secrets (config.json secrets): the names are decided by conditions known at plan time, the values may be
  # unknown until apply. A secret without a value here stays empty.
  secret_values = merge(
    local.db.enabled ? {
      "db-password" = module.database.password
      "db-url"      = module.database.database_url
    } : {},
    var.cloudflare_api_token != null ? { "cloudflare-api-token" = var.cloudflare_api_token } : {},
    # RabbitMQ of the cluster (manifests/backend01): External Secrets puts them into the secret osm/osm-backend-01
    {
      "rabbitmq-user"     = local.rabbitmq_user
      "rabbitmq-password" = random_password.rabbitmq.result
      "rabbitmq-url"      = "amqp://${local.rabbitmq_user}:${random_password.rabbitmq.result}@osm-rabbitmq:5672"
    },
  )
  rabbitmq_user = "osm"
}

# no special characters: the password is part of rabbitmq-url
resource "random_password" "rabbitmq" {
  length  = 32
  special = false
}

provider "google" {
  project = local.gcp.project_id
  region  = local.gcp.region
}

provider "azurerm" {
  features {

  }
}

# Configured even when no VM is in AWS: then with placeholder credentials, so that no AWS login is needed
provider "aws" {
  region = local.aws.region

  access_key                  = contains(local.clouds, "aws") ? null : "unused"
  secret_key                  = contains(local.clouds, "aws") ? null : "unused"
  skip_credentials_validation = !contains(local.clouds, "aws")
  skip_requesting_account_id  = !contains(local.clouds, "aws")
  skip_metadata_api_check     = true

  # the role bootstrap/bootstrap.sh creates for OpenTofu (TF_VAR_aws_role_arn in terraform.env); without it: your own credentials
  dynamic "assume_role" {
    for_each = contains(local.clouds, "aws") && var.aws_role_arn != null ? [var.aws_role_arn] : []

    content {
      role_arn     = assume_role.value
      session_name = "${local.name}-tofu"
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

# user public ip
data "http" "my_ip" {
  url = "https://checkip.amazonaws.com"
}

module "iam" {
  source = "./modules/iam"

  clouds           = local.clouds
  name             = local.name
  project_id       = local.gcp.project_id
  bucket           = local.config.storage.bucket
  artifacts_prefix = local.config.storage.artifacts_prefix
  instances        = local.instances
  roles            = local.config.iam.roles
  secret_ids       = module.secrets.secret_ids
  ssh_user         = local.config.ssh.user
  public_key_path  = local.config.ssh.public_key
}

module "secrets" {
  source = "./modules/secrets"

  cloud      = local.cluster_cloud
  name       = local.name
  project_id = local.gcp.project_id
  region     = local.gcp.region
  names      = local.config.secrets
  values     = local.secret_values
}

module "network" {
  source = "./modules/network"

  clouds = local.clouds
  name   = local.name
  gcp    = local.gcp
  aws    = local.aws
}

module "routes" {
  source = "./modules/routes"

  clouds     = local.clouds
  name       = local.name
  gcp_region = local.gcp.region
  networks   = module.network.networks
}

module "firewall" {
  source = "./modules/firewall"

  clouds            = local.clouds
  name              = local.name
  networks          = module.network.networks
  bastion_cidrs     = local.bastion_cidrs
  bastion_ports     = local.config.k3s.bastion_ports
  cluster_tcp_ports = local.config.k3s.cluster_ports.tcp
  cluster_udp_ports = local.config.k3s.cluster_ports.udp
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
}

module "bastion" {
  source = "./modules/bastion"

  name            = local.name
  bastions        = local.bastions
  networks        = module.network.networks
  security_groups = module.firewall.security_groups
  access          = module.iam.access
}

module "loadbalancing" {
  source = "./modules/loadbalancing"

  clouds     = [local.cluster_cloud]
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
    }
  }
}

# Records of dns.domains -> the external load balancer. Needs cloudflare_api_token (Zone:Zone:Read, Zone:DNS:Edit)
module "dns" {
  source = "./modules/dns"
  count  = var.cloudflare_api_token != null ? 1 : 0

  zone    = local.config.dns.zone
  domains = local.config.dns.domains
  address = module.loadbalancing.ingress_address
}

module "database" {
  source = "./modules/database"

  cloud                 = local.cluster_cloud
  name                  = local.name
  gcp_region            = local.gcp.region
  networks              = module.network.networks
  client_security_group = lookup(module.firewall.security_groups, local.node_tag, null)

  enabled = local.db.enabled
  settings = {
    version             = local.db.version
    tier                = local.config.providers[local.cluster_cloud].db_sizes[local.db.size]
    zone                = local.config.providers[local.cluster_cloud].zones[local.db.az]
    ha                  = local.db.ha
    backups             = local.db.backups
    disk_size_gb        = local.db.disk_size_gb
    database            = local.db.database
    user                = local.db.user
    peering_cidr        = local.db.peering_cidr
    deletion_protection = local.db.deletion_protection
  }
}

# Auth key and policy of the tailnet the bastions join. Needs the OAuth client (scopes auth_keys, policy_file)
module "tailscale" {
  source = "./modules/tailscale"
  count  = var.tailscale_oauth_client_id != null ? 1 : 0

  name        = local.name
  tag         = local.config.tailscale.tag
  routes      = [for cloud in local.clouds : local.config.providers[cloud].cidr]
  manage_acl  = local.config.tailscale.manage_acl
  expiry_days = local.config.tailscale.key_expiry_days
}

# Alerts (config.json monitoring): 5xx share of nginx in osm-frontend (logs of the Ops Agent) and the disk of Cloud SQL
module "monitoring" {
  source = "./modules/monitoring"
  count  = local.cluster_cloud == "gcp" ? 1 : 0

  name                = local.name
  project_id          = local.gcp.project_id
  notification_emails = local.config.monitoring.notification_emails
  alerts              = local.config.monitoring.alerts
  database_enabled    = local.db.enabled
  database_instance   = module.database.instance_name
}
