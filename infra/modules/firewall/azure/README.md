# firewall / azure

One application security group per role and a network security group on the VM subnet: `network_flows` become allow rules between groups, the operator CIDRs may SSH to the bastion, all other VNet traffic is denied.

Called through the `firewall` dispatcher (`azure = {...}` or null); see `terraform/main.tf`.

## Inputs

| Name | Type | Description |
|---|---|---|
| `name` | `string` | Name prefix. |
| `location` | `string` | Azure region. |
| `resource_group_name` | `string` | Resource group of the network. |
| `vm_subnet` | `string` | VM subnet CIDR (the target of flows to "*"). |
| `vm_subnet_id` | `string` | VM subnet the security group is attached to. |
| `roles` | `set(string)` | Roles of the Azure VMs (bastion included); one application security group each. |
| `flows` | `object(...)` | network_flows that apply to Azure, with port numbers (from vm-config). |
| `admin_cidrs` | `list(string)` | Operator addresses allowed to SSH to the bastion. |
| `bastion_ssh_port` | `number` | SSH port of the bastion. |

## Outputs

| Name | Description |
|---|---|
| `application_security_group_ids` | Application security group ID per role. |
