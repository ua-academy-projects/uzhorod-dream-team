# Cloud-neutral network_flows -> GCP firewall rules, AWS security group rules, Azure NSG rules.
locals {
  # Cloud-neutral network flows -> GCP firewall rules and AWS security group rules.
  # The K3s flows (kubernetes.tf) stay in the cluster's cloud.
  flows = concat(
    [for flow in try(local.configuration.network_flows, []) : merge(flow, {
      protocol = try(flow.protocol, "tcp")
      requires = try(flow.requires, null)
      clouds   = try(flow.clouds, ["gcp", "aws", "azure"])
    })],
    [for flow in local.k3s_flows : merge(flow, {
      requires = null
      clouds   = [local.kubernetes_cloud]
    })]
  )
  # "*" = every internal VM: each application VM's group tag plus internal-service.
  gcp_internal_tags = distinct(concat(flatten([for vm in values(local.gcp_instances) : [for group in vm.network_groups : "${group}-service"]]), ["internal-service"]))
  gcp_flow_rules = [for flow in local.flows : {
    name        = "allow-${flow.name}"
    source_tags = [for group in flow.from : "${group}-service"]
    target_tags = flow.to == ["*"] ? local.gcp_internal_tags : [for group in flow.to : "${group}-service"]
    allowed     = [{ protocol = flow.protocol, port_keys = flow.port_keys }]
    requires    = flow.requires
  } if contains(flow.clouds, "gcp")]
  # Edge rules (CIDR sources such as the web or IAP) stay in clouds.gcp.firewall.rules.
  gcp_firewall_rules = concat([for rule in local.gcp.firewall.rules : merge(rule, { requires = null })], local.gcp_flow_rules)

  # AWS keys: <source>_<port key>, or <source>_database for the database flow,
  # with :<target> appended when a flow has several targets.
  aws_database_target = try(local.aws.database.provider, "") == "rds" ? "database" : "postgres"
  aws_flow_rules = { for rule in flatten([
    for flow in local.flows : [
      for pair in setproduct(flow.from, flow.to, flow.port_keys) : {
        key      = "${pair[0]}_${flow.requires == "self_managed_database" ? "database" : pair[2]}${length(flow.to) > 1 ? ":${pair[1]}" : ""}"
        source   = pair[0]
        target   = flow.requires == "self_managed_database" ? local.aws_database_target : pair[1]
        port     = local.ports[pair[2]]
        protocol = flow.protocol
      }
    ] if contains(flow.clouds, "aws") && !contains(flow.to, "*") && (flow.requires != "hybrid_backend" || local.configuration.application.app_backend == "hybrid")
  ]) : rule.key => { source = rule.source, target = rule.target, port = rule.port, protocol = rule.protocol } }

  # Azure: one application security group per role; "*" targets the whole VM subnet.
  azure_roles = toset(concat([for vm in values(local.azure_instances) : vm.role], local.azure_bastion == null ? [] : ["bastion"]))
  azure_flow_rules = [for flow in local.flows : {
    name     = flow.name
    from     = flow.from
    to       = flow.to
    protocol = flow.protocol
    ports    = [for key in flow.port_keys : local.ports[key]]
    } if contains(flow.clouds, "azure") && length(setintersection(toset(flow.from), local.azure_roles)) > 0 && (
    contains(flow.to, "*") || length(setintersection(toset(flow.to), local.azure_roles)) > 0
    ) && flow.requires != "self_managed_database" && (flow.requires != "hybrid_backend" || local.configuration.application.app_backend == "hybrid")
  ]
}
