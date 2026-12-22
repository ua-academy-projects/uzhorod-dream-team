# Terraform: GCP, AWS and Azure

`infra/` is one root module with one GCS backend for all three clouds. Every VM
chooses its cloud in `config.json`, so one plan can hold resources in all of
them. The configuration is described in
[docs/CONFIGURATION.md](../docs/CONFIGURATION.md), the deployment that follows
in [docs/DEPLOYMENT.md](../docs/DEPLOYMENT.md).

## Layout

| Path | Purpose |
|---|---|
| `versions.tf` | Terraform (>= 1.9, < 2.0) and provider versions, GCS backend |
| `providers.tf` | Provider configuration |
| `variables.tf` | Config file paths and per-operator inputs |
| `locals.tf` | Loads `config.json` and `monitoring.json`, prepares module inputs |
| `main.tf` | Module wiring |
| `checks.tf` | Plan-time checks that need Terraform values |
| `outputs.tf` | Per-VM ids and addresses, cloud-specific outputs |
| `modules/` | One folder per concern |
| `resolve/` | Offline root that writes `.deploy/resolved.json` for Ansible |
| `bootstrap/` | One-time GCP project and state bucket setup |

## Modules

`modules/vm-config` has no resources: it resolves every VM (profiles,
cloud-neutral words, `ip_index`, bastions, network flows) once, for this root
and for `resolve/`.

Each concern used by more than one cloud is a dispatcher with one child per
cloud: `network`, `firewall`, `compute`, `access`, `secrets`, `registry`,
`database`, `dns`, `monitoring`, `kubernetes-cluster` (GKE/AKS/EKS),
`kubernetes-monitoring` (its alerts). The root passes each dispatcher `gcp = {...}`,
`aws = {...}`, `azure = {...}`, or `null` where that cloud needs nothing; the
calls to the children are static, Terraform never selects a provider by string.
A new cloud therefore adds a child and one input, not new blocks in `main.tf`.

Modules used by one cloud only are flat: `k3s-node-identity` and
`load-balancer` (GCP) and `intercloud-routes` (routes through the bastions).

`monitoring/gcp` splits its resources by topic: services, IAM, uptime, alerts,
dashboard, HTTP errors.

## Bastions and private routing between clouds

One bastion is created in each cloud that has VMs: GCP through IAP, AWS through
Systems Manager, Azure over SSH from `azure_admin_cidrs`. With VMs in more than
one cloud and `intercloud.enabled = true` the bastions become Tailscale subnet
routers, `intercloud-routes` adds the private routes through them, and firewalls
allow only `intercloud.allowed_ports`. Existing managed NATs are used.

Before such a plan, create a Tailscale auth key for `tag:datamonitor-router` and
store it in the secrets named by `clouds.gcp.compute.bastion.auth_secret_id` and
`clouds.aws.compute.bastion.auth_secret_name`; each bastion can read only its
own. Then merge into the existing tailnet policy (do not use `tailscale_acl`, it
replaces the whole policy):

```json
{
  "tagOwners": { "tag:datamonitor-router": ["autogroup:admin"] },
  "autoApprovers": { "routes": {
    "10.10.0.0/24": ["tag:datamonitor-router"],
    "10.20.0.0/24": ["tag:datamonitor-router"]
  } },
  "grants": [
    { "src": ["10.10.0.0/24"], "dst": ["10.20.0.0/24"], "ip": ["tcp:8000", "tcp:5432", "tcp:5672", "tcp:6379"] },
    { "src": ["10.20.0.0/24"], "dst": ["10.10.0.0/24"], "ip": ["tcp:8000", "tcp:5432", "tcp:5672", "tcp:6379"] }
  ]
}
```

The CIDRs and ports must match `clouds.*.network` and `intercloud.allowed_ports`.
Moving a VM to another cloud does not by itself make the application work
across the two private networks.

## Azure

A VM goes to Azure with `"cloud": "azure"`; `clouds.azure.compute` translates the
words like the other clouds.

- `network/azure`: resource group, VNet and VM subnet (default outbound access,
  no NAT gateway);
- `firewall/azure`: an application security group per role and an NSG on the VM
  subnet built from `network_flows`; SSH to the bastion only from
  `azure_admin_cidrs`; other VNet traffic is denied;
- `compute/azure`: VMs with static private addresses and system-assigned
  identities; the bastion has a public IP, and cloud-init moves SSH to
  `ports.bastion_ssh`;
- `secrets/azure`: Key Vault (RBAC), the operator is Secrets Officer;
- `registry/azure`: ACR Basic without an admin user;
- `database/azure`: PostgreSQL Flexible Server with private access only, in its
  own small VNet (`database.cidr`, `database.region`) peered with the VM VNet;
- `access/azure`: Key Vault Secrets User and, for `read_images`, AcrPull.

Trial subscription limits: 4 vCPU per region, B-series VMs are not offered in
`westeurope` (VMs are in `swedencentral`), and PostgreSQL cannot be created in
`swedencentral` (the database is in `northeurope`). The resource providers the
deployment uses (VMs, network, Key Vault, PostgreSQL, registry, AKS, Log
Analytics, alerts) are listed in `providers.tf` and registered by Terraform when
missing. Changes need an Azure login with MFA (`az login` with
`--claims-challenge` when Azure asks for it). Connect with
`ssh -J datamonitor@<bastion_public_ip>:<ports.bastion_ssh> datamonitor@<private_ip>`
(values in `terraform output azure`).

## Guards

- The AWS provider works only in `clouds.aws.account_id` (`allowed_account_ids`);
  `-var=expected_account_id=...` overrides it.
- VMs, disks, Secret Manager secrets, the image repository, Cloud SQL and its
  private service access have `prevent_destroy` or deletion protection. Replacing
  or removing them means changing the guard deliberately after saving the data.
  This guards the plan, not the cloud console.
- The Google provider stays pinned to 6.8.0 for the adopted Cloud SQL instance.

## Commands

```bash
make tf-init-local     # init -backend=false, for local checks
make tf-validate       # config validation, fmt -check, validate
make test              # offline: pytest for the validator, terraform test for vm-config
make tf-plan           # needs credentials for every cloud in use
make tf-plan TF_ARGS='-target=module.compute'
```

Per-operator inputs (`iap_members`, `image_publishers`, `azure_admin_cidrs`) go to
`infra/operators.auto.tfvars.json` (gitignored; copy the `.example`). Other
config files: `-var='config_file=/abs/path'`, `-var='monitoring_file=/abs/path'`;
relative paths are resolved from `infra/`. The plan is saved to
`/tmp/datamonitor.tfplan`; credentials, state, tfvars and plans are never
committed. Local checks do not prove the live infrastructure has no drift:
review an authenticated plan before every apply.
