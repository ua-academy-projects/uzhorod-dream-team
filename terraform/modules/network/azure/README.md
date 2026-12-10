# network / azure

Resource group, virtual network and the VM subnet (default outbound access, no NAT gateway).

Called through the `network` dispatcher (`azure = {...}` or null); see `terraform/main.tf`.

## Inputs

| Name | Type | Description |
|---|---|---|
| `name` | `string` | Name prefix for the resource group, virtual network and subnets. |
| `region` | `string` | Azure region, e.g. swedencentral. |
| `cidr` | `string` | Virtual network address space. |
| `vm_subnet` | `string` | Subnet for the VMs and the bastion. |

## Outputs

| Name | Description |
|---|---|
| `resource_group_name` | Resource group that holds every Azure resource of the deployment. |
| `location` | Azure region of the resource group. |
| `vnet_name` | Virtual network name. |
| `vnet_id` | Virtual network ID. |
| `vm_subnet_id` | VM subnet ID. |
