locals {
  cfg         = var.config
  provider    = try(local.cfg.provider, "gcp")
  clouds      = try(local.cfg.clouds, {})
  vms         = try(local.cfg.vms, {})
  defaults    = local.cfg.vm_defaults
  psa         = try(local.cfg.app.POSTGRES_BACKEND, "") == "cloudsql"
  size_fields = ["machine_type", "image", "disk_type", "disk_gb"]
  catalogs    = ["machine_type", "image", "disk_type"]
  admin_cidr  = "100.64.0.0/10"

  vm_cloud    = { for k, v in local.vms : k => try(v.cloud, local.provider) }
  roles       = { for k, v in local.vms : k => try(v.role, "server") }
  vm_keys     = toset(keys(local.vms))
  server_keys = toset([for k, r in local.roles : k if r == "server"])
  agent_keys  = toset([for k, r in local.roles : k if r == "agent"])

  bastion_cfg    = { for c, s in local.clouds : c => s.bastion if can(s.bastion) }
  bastion_clouds = toset(keys(local.bastion_cfg))
  k8s            = try(local.cfg.kubernetes, { type = "k3s" })
  managed        = try(local.k8s.type, "k3s") == "managed"
  k8s_cloud      = local.managed ? local.k8s.cloud : null
  aks            = local.managed && local.k8s_cloud == "azure"
  eks            = local.managed && local.k8s_cloud == "aws"
  flavors        = { gcp = "gke", azure = "aks", aws = "eks" }

  nat_clouds  = toset(concat(values(local.vm_cloud), local.managed ? [local.k8s_cloud] : []))
  clouds_used = setunion(local.nat_clouds, local.bastion_clouds)

  places = { for c, s in local.clouds : c => merge({ region = local.cfg.project.region, zone = local.cfg.project.zone }, try(s.place, {})) }
  locations = merge(
    {
      aws   = { region = "us-east-1", zone = "us-east-1a" }
      azure = { region = "westeurope", zone = "1" }
    },
    {
      for c, s in local.clouds : c => {
        region = try(s.region[local.places[c].region].name, null)
        zone   = try(s.region[local.places[c].region].zones[local.places[c].zone], null)
      }
    },
  )

  vm_sizes      = { for k, v in local.vms : k => { for f in local.size_fields : f => try(v[f], local.defaults[f]) } }
  bastion_sizes = { for c, b in local.bastion_cfg : c => { for f in local.size_fields : f => try(b[f], local.defaults[f]) } }

  vm_specs = {
    for k, v in local.vms : k => {
      cloud        = local.vm_cloud[k]
      role         = local.roles[k]
      ip           = v.ip
      machine_type = try(local.clouds[local.vm_cloud[k]].machine_type[local.vm_sizes[k].machine_type], null)
      image        = try(local.clouds[local.vm_cloud[k]].image[local.vm_sizes[k].image], null)
      disk_type    = try(local.clouds[local.vm_cloud[k]].disk_type[local.vm_sizes[k].disk_type], null)
      disk_gb      = local.vm_sizes[k].disk_gb
    }
  }

  bastion_specs = {
    for c, b in local.bastion_cfg : c => {
      ip           = b.ip
      ssh          = b.ssh
      machine_type = try(local.clouds[c].machine_type[local.bastion_sizes[c].machine_type], null)
      image        = try(local.clouds[c].image[local.bastion_sizes[c].image], null)
      disk_type    = try(local.clouds[c].disk_type[local.bastion_sizes[c].disk_type], null)
      disk_gb      = local.bastion_sizes[c].disk_gb
    }
  }

  subnets         = { for c, s in local.clouds : c => s.subnet_cidr }
  bastion_subnets = { for c, s in local.clouds : c => c == "aws" ? s.public_subnet_cidr : s.subnet_cidr }
  peer_node_cidrs = {
    for c in local.clouds_used : c => [for p in sort(local.nat_clouds) : local.subnets[p] if p != c && can(local.subnets[p])]
  }
  routed_cidrs = {
    for c in local.clouds_used : c => concat(
      local.peer_node_cidrs[c],
      c != "gcp" && local.psa && contains(local.clouds_used, "gcp") ? [local.clouds.gcp.psa_cidr] : [],
      c != "azure" && local.aks ? compact([local.apiserver]) : [],
      c != "aws" && local.eks ? [local.k8s.pod_cidr] : [],
      [local.admin_cidr],
    )
  }
  routes = {
    for c in local.bastion_clouds : c => concat(
      distinct(compact([local.subnets[c], lookup(local.bastion_subnets, c, "")])),
      c == "gcp" && local.psa ? [local.clouds.gcp.psa_cidr] : [],
      c == "azure" && local.aks ? compact([local.apiserver]) : [],
      c == "aws" && local.eks ? [local.k8s.pod_cidr] : [],
    )
  }

  k8s_pool = local.managed ? local.k8s.node_pool : null
  k8s_managed = local.managed ? {
    type         = "managed"
    cloud        = local.k8s_cloud
    name         = "${local.cfg.project.name_prefix}-${local.flavors[local.k8s_cloud]}"
    version      = local.k8s.version
    pod_cidr     = local.k8s.pod_cidr
    service_cidr = local.k8s.service_cidr
    node_subnets = local.node_subnets
    node_pool = {
      machine_type = try(local.clouds[local.k8s_cloud].machine_type[local.k8s_pool.machine_type], null)
      disk_type    = try(local.clouds[local.k8s_cloud].disk_type[local.k8s_pool.disk_type], null)
      disk_gb      = local.k8s_pool.disk_gb
      count        = local.k8s_pool.count
    }
  } : null
  kubernetes = jsondecode(local.managed ? jsonencode(local.k8s_managed) : jsonencode({ type = "k3s" }))

  reserved_offsets = { gcp = [0, 1, -2, -1], aws = [0, 1, 2, 3, -1], azure = [0, 1, 2, 3, -1] }
  addresses = concat(
    [for k, s in local.vm_specs : { what = "vms.${k}.ip", ip = s.ip, cloud = s.cloud, cidr = try(local.subnets[s.cloud], null) }],
    [for c, s in local.bastion_specs : { what = "clouds.${c}.bastion.ip", ip = s.ip, cloud = c, cidr = try(local.bastion_subnets[c], null) }],
  )
  ips_seen      = [for a in local.addresses : a.ip]
  duplicate_ips = distinct([for ip in local.ips_seen : ip if length([for x in local.ips_seen : x if x == ip]) > 1])
  outside = [
    for a in local.addresses : "${a.what} ${a.ip} is outside ${coalesce(a.cidr, "a missing subnet")}"
    if !try(cidrhost("${a.ip}/${split("/", a.cidr)[1]}", 0) == cidrhost(a.cidr, 0), false)
  ]
  reserved = [
    for a in local.addresses : "${a.what} ${a.ip} is a reserved address of ${a.cidr}"
    if try(contains([for n in local.reserved_offsets[a.cloud] : cidrhost(a.cidr, n)], a.ip), false)
  ]

  top_ranges = concat(
    can(local.clouds.gcp) ? [local.clouds.gcp.subnet_cidr, local.clouds.gcp.psa_cidr] : [],
    can(local.clouds.aws) ? [local.clouds.aws.vpc_cidr] : [],
    can(local.clouds.azure) ? [local.clouds.azure.vnet_cidr] : [],
    [local.admin_cidr],
  )
  range_pairs = concat(
    flatten([for i, a in local.top_ranges : [for j, b in local.top_ranges : { a = a, b = b } if j > i]]),
    can(local.clouds.aws) ? [{ a = local.clouds.aws.subnet_cidr, b = local.clouds.aws.public_subnet_cidr }] : [],
  )
  overlaps = [
    for p in local.range_pairs : "${p.a} and ${p.b} overlap"
    if cidrhost("${split("/", p.a)[0]}/${min(tonumber(split("/", p.a)[1]), tonumber(split("/", p.b)[1]))}", 0) == cidrhost("${split("/", p.b)[0]}/${min(tonumber(split("/", p.a)[1]), tonumber(split("/", p.b)[1]))}", 0)
  ]
  k8s_ranges = local.managed ? [{ n = "kubernetes.pod_cidr ", c = local.k8s.pod_cidr }, { n = "kubernetes.service_cidr ", c = local.k8s.service_cidr }] : []
  k8s_pairs = concat(
    length(local.k8s_ranges) == 2 ? [{ a = local.k8s_ranges[0], b = local.k8s_ranges[1] }] : [],
    flatten([for k in local.k8s_ranges : [for r in local.top_ranges : { a = k, b = { n = "", c = r } }]]),
  )
  k8s_overlaps = [
    for p in local.k8s_pairs : "${p.a.n}${p.a.c} and ${p.b.n}${p.b.c} overlap"
    if cidrhost("${split("/", p.a.c)[0]}/${min(tonumber(split("/", p.a.c)[1]), tonumber(split("/", p.b.c)[1]))}", 0) == cidrhost("${split("/", p.b.c)[0]}/${min(tonumber(split("/", p.a.c)[1]), tonumber(split("/", p.b.c)[1]))}", 0)
  ]
  apiserver = try(local.clouds.azure.apiserver_subnet_cidr, null)
  apiserver_ok = !local.aks || try(
    tonumber(split("/", local.apiserver)[1]) >= tonumber(split("/", local.clouds.azure.vnet_cidr)[1]) &&
    cidrhost("${split("/", local.apiserver)[0]}/${split("/", local.clouds.azure.vnet_cidr)[1]}", 0) == cidrhost(local.clouds.azure.vnet_cidr, 0) &&
    cidrhost("${split("/", local.apiserver)[0]}/${min(tonumber(split("/", local.apiserver)[1]), tonumber(split("/", local.clouds.azure.subnet_cidr)[1]))}", 0) != cidrhost("${split("/", local.clouds.azure.subnet_cidr)[0]}/${min(tonumber(split("/", local.apiserver)[1]), tonumber(split("/", local.clouds.azure.subnet_cidr)[1]))}", 0),
    false
  )

  aws_zone_keys = try(sort(keys(local.clouds.aws.region[local.places.aws.region].zones)), [])
  eks_zone_keys = local.eks ? distinct(concat([for z in local.aws_zone_keys : z if z == try(local.places.aws.zone, "")], local.aws_zone_keys)) : []
  node_subnets = {
    for i, z in slice(local.eks_zone_keys, 0, min(2, length(local.eks_zone_keys))) :
    local.clouds.aws.region[local.places.aws.region].zones[z] => try(cidrsubnet(local.k8s.pod_cidr, 1, i), null)
  }
  private_ranges = ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"]
  range_of = { for n, c in {
    vpc      = try(local.clouds.aws.vpc_cidr, null)
    pods     = try(local.k8s.pod_cidr, null)
    services = try(local.k8s.service_cidr, null)
    } : n => try([for r in local.private_ranges : r if tonumber(split("/", c)[1]) >= tonumber(split("/", r)[1]) && cidrhost("${split("/", c)[0]}/${split("/", r)[1]}", 0) == cidrhost(r, 0)][0], null)
  }
  prefix_of       = { for n in ["pod_cidr", "service_cidr"] : n => try(tonumber(split("/", local.k8s[n])[1]), 0) }
  eks_pods_ok     = !local.eks || (local.prefix_of.pod_cidr >= 16 && local.prefix_of.pod_cidr <= 23 && local.range_of.pods != null && try(local.range_of.pods == local.range_of.vpc, false))
  eks_services_ok = !local.eks || (local.prefix_of.service_cidr >= 12 && local.prefix_of.service_cidr <= 24 && local.range_of.services != null)
  eks_zones_ok    = !local.eks || !can(local.clouds.aws) || length(local.node_subnets) == 2

  k8s_no_router     = local.managed && !can(local.bastion_cfg[local.k8s_cloud])
  k8s_no_gcp_router = local.managed && local.k8s_cloud != "gcp" && local.psa && !can(local.bastion_cfg.gcp)

  inner_ranges = concat(
    can(local.clouds.aws) ? [{ a = local.clouds.aws.subnet_cidr, b = local.clouds.aws.vpc_cidr }, { a = local.clouds.aws.public_subnet_cidr, b = local.clouds.aws.vpc_cidr }] : [],
    can(local.clouds.azure) ? [{ a = local.clouds.azure.subnet_cidr, b = local.clouds.azure.vnet_cidr }] : [],
  )
  not_inside = [
    for p in local.inner_ranges : "${p.a} is not inside ${p.b}"
    if !(tonumber(split("/", p.a)[1]) >= tonumber(split("/", p.b)[1]) && cidrhost("${split("/", p.a)[0]}/${split("/", p.b)[1]}", 0) == cidrhost(p.b, 0))
  ]

  catalog_errors = concat(
    local.managed ? [
      for f in ["machine_type", "disk_type"] : "kubernetes.node_pool.${f} '${local.k8s_pool[f]}' is not in clouds.${local.k8s_cloud}.${f}"
      if !try(contains(keys(local.clouds[local.k8s_cloud][f]), local.k8s_pool[f]), false)
    ] : [],
    flatten([for k, v in local.vms : [
      for f in local.catalogs : "vms.${k}.${f} '${local.vm_sizes[k][f]}' is not in clouds.${local.vm_cloud[k]}.${f}"
      if !try(contains(keys(local.clouds[local.vm_cloud[k]][f]), local.vm_sizes[k][f]), false)
    ]]),
    flatten([for c, b in local.bastion_cfg : [
      for f in local.catalogs : "clouds.${c}.bastion.${f} '${local.bastion_sizes[c][f]}' is not in clouds.${c}.${f}"
      if !try(contains(keys(local.clouds[c][f]), local.bastion_sizes[c][f]), false)
    ]]),
  )

  small_types = {
    gcp   = ["e2-micro", "f1-micro", "g1-small"]
    azure = ["Standard_B1ls", "Standard_B1s", "Standard_B2ats_v2", "Standard_B2ts_v2", "Standard_B2pts_v2"]
    aws   = ["t3.nano", "t3.micro", "t3a.nano", "t3a.micro", "t2.nano", "t2.micro", "t4g.nano", "t4g.micro"]
  }
  gcp_disk_specs = merge(
    { for k, s in local.vm_specs : k => s if s.cloud == "gcp" },
    { for c, b in local.bastion_specs : "${c}-jump" => b if c == "gcp" },
  )
  gcp_disk_mismatch = sort([
    for k, s in local.gcp_disk_specs : "${k} (${s.machine_type}, ${s.disk_type})"
    if s.machine_type != null && s.disk_type != null && (
      (can(regex("^(n4|n4d|n4a|c4|c4a|c4d|c3|c3d|h3|x4|m4)-", s.machine_type)) && startswith(s.disk_type, "pd-")) ||
      (can(regex("^(e2|n1|f1|g1)-", s.machine_type)) && startswith(s.disk_type, "hyperdisk-"))
    )
  ])
  small_nodes = sort([for k, s in local.vm_specs : k if contains(lookup(local.small_types, s.cloud, []), coalesce(s.machine_type, "-"))])

  missing_clouds = sort(distinct([for c in concat([local.provider], values(local.vm_cloud), local.managed ? [local.k8s_cloud] : []) : c if !can(local.clouds[c])]))
  no_router      = sort([for c in local.nat_clouds : c if !can(local.bastion_cfg[c])])
  bad_places = sort(concat(
    [for c, s in local.clouds : "clouds.${c}: region '${local.places[c].region}' is not in clouds.${c}.region" if !can(s.region[local.places[c].region])],
    [for c, s in local.clouds : "clouds.${c}: zone '${local.places[c].zone}' is not a zone key of clouds.${c}.region.${local.places[c].region}" if can(s.region[local.places[c].region]) && !can(s.region[local.places[c].region].zones[local.places[c].zone])],
  ))
  foreign_zones = flatten([
    for c, s in local.clouds : [
      for rn, r in try(s.region, {}) : [for zk, z in try(r.zones, {}) : "clouds.${c}.region.${rn}.zones.${zk}" if !can(regex("^${r.name}[^0-9]", z))]
    ] if c != "azure"
  ])
  gcp_agents = [for k in local.agent_keys : k if local.vm_cloud[k] == "gcp"]
}
