# `modules/firewall/aws`

Security groups per network group, service-to-service rules, public web ingress and intercloud ingress from the GCP subnet.

## Usage

As called from `terraform/modules/firewall/main.tf`:

```hcl
module "aws" {
  source   = "./aws"
  count    = var.aws_config == null ? 0 : 1
  name     = var.aws_config.name
  vpc_id   = var.aws_vpc_id
  vpc_cidr = var.aws_config.network.cidr
  services = setunion(
    toset(flatten([for vm in values(var.aws_instances) : tolist(vm.network_groups)])),
    var.aws_config.database.provider == "rds" ? toset(["database"]) : toset([])
  )
  rules = {
    for key, rule in var.aws_rules : key => rule
    if contains(setunion(
      toset(flatten([for vm in values(var.aws_instances) : tolist(vm.network_groups)])),
      var.aws_config.database.provider == "rds" ? toset(["database"]) : toset([])
      ), rule.source) && contains(setunion(
      toset(flatten([for vm in values(var.aws_instances) : tolist(vm.network_groups)])),
      var.aws_config.database.provider == "rds" ? toset(["database"]) : toset([])
    ), rule.target)
  }
  web_cidrs        = contains(keys(var.aws_instances), "ui") ? toset(var.aws_config.web_cidrs) : toset([])
  web_groups       = contains(keys(var.aws_instances), "ui") ? var.aws_instances["ui"].network_groups : toset([])
  web_ports        = toset([var.aws_config.ports.http, var.aws_config.ports.https])
  peer_cidr        = var.aws_peer_cidr
  intercloud_ports = var.intercloud_ports
  bastion_enabled  = var.bastion_enabled
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `name` | `string` | yes | Name prefix for security groups. |
| `vpc_id` | `string` | yes | VPC the security groups belong to. |
| `vpc_cidr` | `string` | yes | VPC CIDR, used for rules that allow traffic from inside the VPC. |
| `services` | `set(string)` | yes | Network groups that get a security group. |
| `rules` | `map(object({ source = string, target = string, port = number }))` | yes | Service-to-service rules keyed by name: source group, target group and TCP port. |
| `web_cidrs` | `set(string)` | yes | CIDRs allowed to reach public web ports. |
| `web_groups` | `set(string)` | yes | Network groups that serve public HTTP/HTTPS. |
| `web_ports` | `set(number)` | yes | Public web ports (HTTP and HTTPS). |
| `peer_cidr` | `string` | no | GCP subnet CIDR allowed in for intercloud traffic; null disables it. |
| `intercloud_ports` | `set(number)` | no | Application ports allowed from the peer cloud. |
| `bastion_enabled` | `bool` | no | Create the bastion security group. |

## Outputs

| Name | Description |
|---|---|
| `ids` | Security group IDs keyed by network group. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
