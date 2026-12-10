# compute / azure

Linux VMs with a static private address, the role's application security group and a system-assigned identity. The bastion also gets a static public IP; cloud-init moves its SSH (`ssh.socket`) to `ssh_port`.

Called through the `compute` dispatcher (`azure = {...}` or null); see `terraform/main.tf`.

## Inputs

| Name | Type | Description |
|---|---|---|
| `location` | `string` | Azure region. |
| `resource_group_name` | `string` | Resource group for the VMs. |
| `subnet_id` | `string` | VM subnet. |
| `application_security_group_ids` | `map(string)` | Application security group ID per role (modules/firewall/azure). |
| `instances` | `object(...)` | Azure VMs from vm-config, keyed by resource key. |
| `bastion` | `object(...)` | The bastion from vm-config, or null. |
| `images` | `object(...)` | clouds.azure.compute.images: OS word to marketplace image. |
| `admin_user` | `string` | Login user created on every VM. |
| `ssh_public_key` | `string` | Operator SSH public key for admin_user. |

## Outputs

| Name | Description |
|---|---|
| `principal_ids` | System-assigned identity of each VM (bastion included), keyed by resource key. |
| `private_ips` | Private address of each VM. |
| `public_ips` | Public address of each VM that has one. |
| `vm_ids` | VM resource IDs. |
