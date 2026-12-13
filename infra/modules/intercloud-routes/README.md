# `modules/intercloud-routes`

Routes the GCP and AWS subnets to each other through the bastion routers, so VMs talk over private IPs.

## Usage

As called from `terraform/main.tf`:

```hcl
module "intercloud_routes" {
  count  = local.intercloud_enabled ? 1 : 0
  source = "./modules/intercloud-routes"

  gcp_network_id = module.network.gcp_network_id
  gcp_cidr       = local.infrastructure.clouds.gcp.network.subnet.cidr
  gcp_router_ip  = module.compute.gcp_bastion_private_ip
  aws_route_tables = {
    public  = module.network.aws_route_table_ids["public"]
    private = module.network.aws_route_table_ids["private"]
  }
  aws_router_eni    = module.compute.aws_bastion_network_interface_id
  aws_private_cidrs = [for subnet in values(local.aws_config.network.private_subnets) : subnet.cidr]
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `gcp_network_id` | `string` | yes | GCP VPC network that gets routes to AWS. |
| `gcp_cidr` | `string` | yes | GCP subnet CIDR routed from AWS. |
| `gcp_router_ip` | `string` | yes | Private IP of the GCP router VM, the next hop for AWS CIDRs. |
| `aws_route_tables` | `map(string)` | yes | AWS route table IDs keyed by "public"/"private". |
| `aws_router_eni` | `string` | yes | ENI of the AWS router, the next hop for the GCP CIDR. |
| `aws_private_cidrs` | `list(string)` | yes | AWS private subnet CIDRs routed from GCP. |

Used from the root module in `terraform/main.tf`; all settings come from `config/config.json`.
