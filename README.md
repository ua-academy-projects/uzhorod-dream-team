# Data Monitor

A web application for collecting and exploring cryptocurrency price history. Fetcher reads prices from public APIs, History periodically stores them in PostgreSQL, and the web interface displays current values and historical data.

> An educational project with separate services, message queues, Docker Compose for local development, and Vagrant for a multi-VM deployment.

## Features

- Fetch prices from configurable HTTP APIs (BTC and ETH via Coinbase by default).
- Store timestamped price history in PostgreSQL.
- Browse current prices and history in a web interface with charts and user preferences.
- Choose between RabbitMQ + Redis (`hybrid`) or PGMQ + HSTORE in PostgreSQL (`postgres`).
- Run locally with Docker Compose or deploy five VMs with Vagrant.

## Architecture

```mermaid
flowchart LR
    UI[UI · FastAPI] -->|HTTP| History[History · Go]
    History -->|Fetch requests| Fetcher[Fetcher · Go]
    History -->|History and preferences| PG[(PostgreSQL · HSTORE)]
    History -. hybrid .-> Rabbit[(RabbitMQ)]
    Fetcher -. hybrid .-> Rabbit
    UI -. hybrid cache .-> Redis[(Redis)]
    History -. postgres mode .-> PGMQ[PGMQ in PostgreSQL]
    Fetcher -. postgres mode .-> PGMQ
    Fetcher --> API[External price APIs]
```

In `hybrid` mode, RabbitMQ carries requests between History and Fetcher, while Redis caches UI preferences. PostgreSQL stores history and preferences. In `postgres` mode, PGMQ in PostgreSQL provides the queue and HSTORE stores preferences; the applications do not connect to RabbitMQ or Redis.

## AWS and GCP infrastructure

The combined [Terraform root](terraform/README.md) reads the infrastructure
sections of `config/config.json`. That file is local (gitignored, it names your
GCP project and AWS account); start from the committed template:

```bash
cp config/config.example.json config/config.json   # then set clouds.gcp.project_id, clouds.aws.account_id and the bucket names
make config-validate
```

`defaults.cloud` sets the default placement; each entry in `instances` can
override `cloud`, `size`, `os`, `ip_index`, zone and disks. Sizes, operating
systems and disk types are **cloud-neutral words**: every cloud translates them
in `clouds.<cloud>.compute.sizes` / `images` / `disk_types` (`small` is
`e2-small` on GCP and `t3.small` on AWS), so moving a VM is one field,
`"cloud": "aws"`. `ip_index` is the host number in the VM's subnet
(`cidrhost(subnet, ip_index)`), not a fixed address. One plan supports VM
resources in both clouds.
Optional `instances.*.groups` adds logical Ansible inventory groups.
`instances.*.role` is the VM's one network identity: GCP maps it to a
`<role>-service` network tag (private VMs also get `internal-service`), AWS
creates/attaches a Security Group, and `network_flows` name roles. It defaults
to the profile name, then `resource_key`, then the instance key, so most VMs
never set it. This keeps Ansible grouping separate from firewall policy.
The top-level `bastion` holds the size, OS and boot disk shared by every
cloud's bastion; `clouds.<cloud>.compute.bastion` keeps only cloud-specific
settings (GCP name, ip_index, SSH port; AWS subnet) and the Tailscale secret.
Modules are organized by function: network, firewall, compute, access, secrets,
registry, database and monitoring.
Each function module dispatches to `gcp/`, `aws/` and `azure/` children. Azure
(`clouds.azure`, VMs with `"cloud": "azure"`) gets a VNet, an NSG built from
`network_flows`, a bastion with SSH from `azure_admin_cidrs`, Key Vault, ACR and a
private PostgreSQL Flexible Server; see `terraform/README.md`.

Run `make test`, `make tf-init-local` and `make tf-validate` for local checks.
`make test` needs no cloud access: pytest checks the config validator against
`config/config.example.json`, and `terraform test` checks the VM resolver
(`terraform/modules/vm-config/tests`). Besides the JSON Schema, the validator
checks that the configuration fits together: every size/os/disk word exists in
the VM's cloud, every `ip_index` fits its subnet and is used once (VMs, bastion,
load balancers), K3s has an odd number of servers, all in GCP, and no VM is
called `bastion`. The AWS provider only works in `clouds.aws.account_id`
(`allowed_account_ids`), whatever credentials are active. Both existing
deployments are represented in the config, and their states have been merged into
the combined GCS backend. Review the [migration record](terraform/MIGRATION.md)
and run a fresh authenticated plan before applying infrastructure changes.
`terraform/` is the only maintained root. Previous working directories and the
AWS source state remain privately under ignored `.deploy/legacy-terraform/` as
rollback evidence; they are not runnable infrastructure entry points.

## Deploy to GCP

From the repository root, after the one-time Registry/IAP setup and local
authentication:

```bash
make setup       # once per machine: local Python environment and Ansible collections
make deploy      # validate/build a release, start existing VMs, deploy all services
make deploy-ui   # update UI only, without system preparation
```

Commit and push changes in `DataFetcher/` before deploying. Releases are saved in
`.deploy/releases/` by the most recent application commit; repeated deployments
reuse that manifest and its immutable image digests. Terraform is never applied
by these commands. Bootstrap instructions are in
[terraform/bootstrap/README.md](terraform/bootstrap/README.md). For Ansible,
authenticate with `gcloud auth login` and `gcloud auth application-default login`,
then run `make setup`. SSH access also requires the configured key and trusted host keys.

### GCP configuration and shared deployment roles

`config/config.json` combines shared application/controller settings with
infrastructure: `ports`, `deployment`, `application`, SSH settings, `defaults`,
`instances` and `clouds`. The full file is checked against
[`config/config.schema.json`](config/config.schema.json) before a Terraform
plan; run `make config-validate` to check it directly. Ansible reads resolved VMs and firewall rules
from `.deploy/resolved.json` (`make resolve`) and the rest from `clouds.gcp`. Bootstrap-only project settings are in
`clouds.gcp.bootstrap`. `monitoring.json` remains separate because Terraform
and Ansible consume its monitoring settings independently. AWS EC2 discovery
through Systems Manager is available with `make configure-aws`. Install the AWS
CLI and Session Manager Plugin on the controller; `make setup` installs the
`amazon.aws` collection and boto3. The bastion SSH port is
`ports.bastion_ssh`, shared by the GCP and Azure bastions (the AWS bastion is
reached through Systems Manager and keeps `ports.ssh`). Firewall `port_keys`
refer only to `ports` keys.
Service-to-service traffic is described once in `network_flows` (groups, port keys,
optional `requires`/`clouds`) and becomes GCP firewall rules (`allow-<name>`) and
AWS security group rules; `clouds.gcp.firewall.rules` keeps only edge rules with
CIDR sources. Repeated VMs share settings through `profiles` (`"profile": "k3s-server"`).
Literal `ports` remain available for additional firewall rules. Set ports in the
shared configuration rather than overriding individual Ansible role variables.
Changing an SSH port also requires an explicit SSH configuration migration.

| Конфіг | Хто його читає | Для чого він потрібен |
|---|---|---|
| `config/config.json` | Terraform, Ansible, bootstrap | Application settings, VM placements, cloud resources та GCP bootstrap. |
| `config/config.schema.json` | `make config-validate`, `make tf-plan` | Перевірка повного JSON-конфігу перед Terraform plan. |
| `monitoring.json` | Terraform та Ansible | Спільні налаштування моніторингу. |
| `.deploy/resolved.json` | Ansible (роль `config`) | ВМ, теги, firewall-правила, розраховані Terraform-модулем `vm-config` (`make resolve`). |
| `ansible/collections/ansible_collections/datamonitor/platform/roles/validate/files/monitoring.schema.json` | Ansible | Перевірка `monitoring.json` до роботи з VM. |
| `ansible.cfg` | Ansible CLI через Makefile | Шляхи ролей/collections, inventory, Python discovery, SSH timeout та pipelining. |
| `terraform/bootstrap/bootstrap.env`, операторські tfvars | Локальні bootstrap/Terraform команди | Дані акаунта, авторизації та дозволених операторів; не комітити. |

Schema-файли залишаються окремими: вони описують правила перевірки, а не
параметри середовища.

### Terraform → Ansible handoff

Terraform and Ansible share deployment intent, but use separate inputs and
have separate change boundaries:

1. `config/config.json` is the source for Terraform, Ansible and bootstrap;
   `monitoring.json` supplies monitoring settings.
   `make tf-plan` validates the full JSON against its schema before generating a
   plan. Review it; applying infrastructure is a separate,
   deliberate operation. `make deploy` never applies Terraform.
2. `make resolve` (run automatically by every playbook target) applies the
   offline `terraform/resolve` root: the same `modules/vm-config` that Terraform
   uses resolves profiles, VM names, zones, tags, disks, service accounts and
   the firewall rules generated from `network_flows`, and writes them to
   `.deploy/resolved.json`. Ansible reads that file instead of re-deriving VMs,
   validates `config.json` with `config/config.schema.json` (plus the
   cross-reference checks in `scripts/validate_config.py`) and `monitoring.json`.
   Operator settings (SSH user/key, OS Login user) are not in `config.json`:
   they come from `ansible/playbooks/group_vars/all/operator.yaml`
   (`DATAMONITOR_SSH_USER`, `DATAMONITOR_SSH_KEY`, `DATAMONITOR_BASTION_USER`).
   `make configure` renders the dynamic inventory to the ignored
   `.deploy/inventory.gcp.yaml`; edit the source configuration, not that file.
3. `make deploy` validates or builds the application release first. Its start
   step checks that every configured GCP VM exists and has a stable power
   state, then starts only stopped VMs. The generated inventory selects the
   configured VMs that are running.
4. GCP Ansible connects through IAP and the bastion, waits for SSH, then runs
   the service playbooks. App images come from the release manifest by immutable
   digest; Ansible retrieves each VM's own secrets during deployment. AWS uses
   the EC2 inventory plugin and SSM connection.

Terraform manages AWS and GCP resources. `make deploy` deploys GCP and
`make deploy-aws` deploys the AWS application path. AWS rollout supports the
container database topology, ECR, Secrets Manager and the configured private VM
roles with the container database. AWS RDS application routing and domain TLS
are not wired into the AWS playbooks. Review and apply infrastructure changes
separately before deploying with Ansible.

For AWS, set a 12-digit `clouds.aws.account_id` and an existing private
`clouds.aws.ansible.ssm.bucket_name` with versioning disabled (suspended is
insufficient if the bucket has historical object versions). `configure-aws`
checks versioning before generating inventory, and SSM transfers request
AES256 server-side encryption. The controller's AWS identity needs ECR upload
and S3 transfer permissions, including `s3:GetBucketVersioning` for the
pre-deploy check. Each VM needs an AMI with SSM Agent; Terraform
attaches its SSM/ECR/Secrets Manager instance profile. Store each service's
environment as a SecretString at `<clouds.aws.name>/<service>/env` in AWS
Secrets Manager. The VM retrieves and writes its secret locally, so the secret
value is not passed through Ansible's S3 file-transfer channel or stored in the
JSON configuration. Example settings (replace the placeholder bucket):

```json
{
  "account_id": "123456789012",
  "ansible": {
    "ssm": { "bucket_name": "TODO-private-ssm-transfer-bucket" }
  }
}
```

Add these fields inside `clouds.aws`. `make deploy-aws` builds a separate AWS
release manifest, starts configured AWS instances, generates dynamic inventory,
and runs the service playbooks. It does not run Terraform.

The service environment in Secret Manager retains credentials and application
settings. On GCP, Ansible replaces only the RabbitMQ/Redis URL host and port with
configured endpoints, preserving credentials, scheme, database/vhost and query.
The transformation happens in private memory before writing the root-owned
`0600` env file. Each enabled hybrid service must have exactly one supported URL
assignment. UI's History URL always comes from the shared configuration.
Compose/Vagrant development settings remain independent.

Values in the env payload may be quoted (`POSTGRES_PASSWORD="..."`). Docker
Compose strips one pair of matching outer quotes, so the K3s deployment does the
same before `kubectl create secret --from-env-file`. Avoid values whose own
first and last characters are quotes: both paths would remove them.

`http_service` shares the Fetcher/History deployment sequence; UI retains its
HTTPS lifecycle and PostgreSQL retains separate render/stop/start steps.
`release_manifest` validates both cached releases and VM deployment inputs.
Release validation/build completes before `start.yaml` powers existing VMs;
explicit rollback manifests may reference an older application commit.

Terraform places the explicitly configured VMs in their selected clouds.
Monitoring's services, IAM, uptime, alerts and dashboard remain separated into
files within its module. State addresses change under the functional wrappers;
the migration guide maps the old module trees to their new addresses. Backup
settings and dependency version ranges are unchanged by this refactor.

Terraform requires CLI 1.9 or newer (below 2.0); the Google provider remains pinned
to 6.8.0 for compatibility with the adopted Cloud SQL instance. Root files separate
version/backend requirements (`versions.tf`), provider configuration (`providers.tf`),
YAML/JSON loading (`locals.tf`) and module wiring (`main.tf`). To select other
configuration files, pass `-var='config_file=/absolute/path/config.json'` and
`-var='monitoring_file=/absolute/path/monitoring.json'`. Relative paths are
resolved from `terraform/`. Ansible and bootstrap use the same repository
config for application and infrastructure settings.

Modules validate VM names/IPs, subnet/region placement, disk sizes, firewall rules
and Cloud SQL peering/backup consistency before resource changes. VM resources,
Secret Manager secrets and the image repository have `prevent_destroy`, alongside
the existing SQL/PSA protection. VM replacement or removal therefore requires
reviewing and deliberately changing the guard after preserving its data.
Switching application backend mode does not remove explicitly listed VMs.
This is a Terraform planning guard, not a backup or protection against deletion
through the cloud console; removing the resource block also removes its guard.

Local checks: `make tf-init-local` followed by `make tf-validate`. Review an authenticated plan before apply;
local validation alone does not prove that the live infrastructure has no drift.

Review Cloud SQL plans while the existing instance is started (`ALWAYS`, with
startup completed). With the pinned provider, a stopped instance can make the existing `history` database appear
absent in a refreshed plan. Start the instance, wait for it to become runnable,
and generate a fresh plan before considering database creation. Terraform's
desired activation policy is `ALWAYS`; an intentional operational stop (`NEVER`)
will therefore differ from that desired state. Stopping resources does not
require destroying them or removing their Terraform configuration.
The Admin API's `RUNNABLE` state also includes instances stopped by their owner;
verify the activation policy and completed operation rather than this field alone
([API state definitions](https://docs.cloud.google.com/sql/docs/postgres/admin-api/rest/v1beta4/instances#SqlInstanceState)).

## K3s cluster on GCP

Three K3s servers (`k3s_servers`, embedded etcd, control-plane taint) and workers (`k3s_workers`) are ordinary VMs in `config/config.json`; the bastion stays the only entry point.

- **API load balancer.** `clouds.gcp.internal_load_balancers.k3s-api` (`ip_index` 30) puts a GCP internal TCP load balancer at `10.10.0.30:6443` in front of the servers. Workers, the bastion and `kubectl` use it. Servers join the first server directly: a passthrough load balancer answers a backend's own requests locally, before K3s runs there.
- **Join token.** Terraform creates the empty secret `datamonitor-k3s-token` (`clouds.gcp.kubernetes.token_secret_id`); the first `make k3s` stores the running cluster's token there, or a new random one, and every later run reads it. The value never enters the Terraform state, and nodes cannot read it.
- **Node identity.** `clouds.gcp.kubernetes` gives every node the `datamonitor-k3s-node` service account: Cloud SQL client, Artifact Registry reader and read access to the service secrets.
- **Application.** `make deploy-k8s` deploys the same release images as the VMs to the `datamonitor` namespace: fetcher, history, ui behind Traefik, and RabbitMQ/Redis for `APP_BACKEND=hybrid`. Nodes pull the images with their own service account through the kubelet credential provider `auth-provider-gcp` (built once on the controller from a pinned commit, cached in `.deploy/bin/`, installed by `make k3s`), so there is no pull secret to refresh.
- **Secrets through Helm.** The [External Secrets Operator](https://external-secrets.io) is installed from its Helm chart (version pinned in `ansible/collections/ansible_collections/datamonitor/platform/roles/k8s_app/defaults/main.yaml`) by the Helm controller built into K3s: a `HelmChart` resource, no helm binary. A `ClusterSecretStore` reads GCP Secret Manager as the node service account, and one `ExternalSecret` per service turns the stored `.env` file into the `<service>-env` secret (Compose quote rules, broker/cache URLs pointed at the in-cluster services) and re-syncs it every hour. Ansible restarts the workloads only when a secret really changed.

```bash
make tf-plan            # review, then apply the plan
make configure          # regenerate the inventory
make k3s                # install/upgrade K3s (join token from Secret Manager)
make deploy-k8s         # deploy the application release
```

## Quick start with Docker Compose

You need Docker with Docker Compose and network access to pull images and call the price APIs.

```powershell
cd DataFetcher
Copy-Item .env.example .env
```

Edit `.env`, set your own passwords, and choose `APP_BACKEND=hybrid` or `APP_BACKEND=postgres`. Then start the services:

```sh
docker compose config
docker compose up --build -d
docker compose ps
```

Open the web UI at [http://localhost:8000](http://localhost:8000). Follow service logs with:

```sh
docker compose logs -f ui history fetcher postgres
```

Stop the services while keeping their data with `docker compose down`. The command `docker compose down -v` also deletes the PostgreSQL, Redis, and RabbitMQ volumes.

## Deploy with Vagrant

> **Legacy local lab.** `Vagrantfile`, `provision/` and `DataFetcher/env_vagrant_example`
> are independent of `config/config.json`, Terraform and Ansible, and use the
> `192.168.56.0/24` host-only network (also the fallback addresses in the service
> code). They are kept for offline experiments; the supported deployments are
> GCP/AWS (above) and Docker Compose.

You need VirtualBox, Vagrant, and a network adapter whose name is set as `BRIDGE` in `Vagrantfile`. Create the local configuration, set your own passwords, and run these commands from the repository root:

```powershell
Copy-Item DataFetcher\env_vagrant_example DataFetcher\.env
vagrant up
```

Vagrant creates five VMs: `postgres` (PostgreSQL, RabbitMQ, and Redis), `fetcher`, `history`, `ui`, and `bastion`. PostgreSQL is available at `192.168.56.13` on the private network. The UI listens on port 8000 on the public network adapter. See the [Vagrant guide](docs/VAGRANT_BROKER_MODE.md) for details.

After changing `.env`, reprovision each service whose container needs the updated environment:

```sh
vagrant provision postgres
vagrant provision fetcher
vagrant provision history
vagrant provision ui
```

## Configuration

| Variable | Purpose |
| --- | --- |
| `APP_BACKEND` | `hybrid` or `postgres`; keep the value consistent across Fetcher, History, and UI |
| `SOURCES` | Comma-separated `name=url` pairs; BTC and ETH are included by default |
| `HISTORY_INTERVAL_SECONDS` | Delay between History requests to Fetcher; the example default is 10 seconds |
| `POSTGRES_*` | PostgreSQL address, database, username, and password |
| `FETCHER_POSTGRES_*` | Credentials for Fetcher's restricted database role |
| `RABBITMQ_URL`, `REDIS_URL` | Connections used in `hybrid` mode |
| `HISTORY_SERVICE_URL` | History service address used by the UI |
| `COOKIE_SECURE` | Set to `true` when the UI uses HTTPS |

Templates: [`.env.example`](DataFetcher/.env.example) for Compose and [`env_vagrant_example`](DataFetcher/env_vagrant_example) for Vagrant. Do not commit `.env` files or private keys.

## HTTP API

| Service | Route | Description |
| --- | --- | --- |
| UI | `GET /` | Web interface |
| UI | `GET /api/sources` | List available sources |
| UI | `GET /api/history?source=btc` | Price history for a source |
| Fetcher | `GET /health` | Fetcher health check |
| Fetcher | `GET /data` or `/data?source=btc` | Latest fetched values |
| History | `GET /health` | History health check |
| History | `GET /history?source=btc&limit=100` | History; `from` and `to` accept RFC 3339 timestamps |
| History | `GET /sources` | Sources stored in the database |

In Compose, Fetcher is published on port 8001, History on 8002, and UI on 8000. For example: `http://localhost:8002/history?source=btc&limit=20`.

## Repository layout

```text
.
├── Vagrantfile
├── provision/                 # VM setup scripts
├── docs/                      # Backend modes and Vagrant guides
└── DataFetcher/
    ├── docker-compose.yml
    ├── fetcher/                # Go: price fetching and request handling
    ├── history/                # Go: collection, PostgreSQL, and API
    ├── ui/                     # FastAPI, templates, CSS, and JavaScript
    └── postgres/               # SQL schema and roles
```

## Troubleshooting

- **Data updates seem infrequent:** check `HISTORY_INTERVAL_SECONDS`. Recreate the Compose container or reprovision `history` in Vagrant after changing it.
- **Services cannot connect after VM startup:** check `vagrant status`, Docker, and logs with `vagrant ssh <vm> -c 'sudo docker logs --tail 100 <container>'`. Make sure all applications use the same `APP_BACKEND` and matching IP addresses.
- **PostgreSQL is not ready:** run `vagrant ssh postgres -c 'sudo docker exec postgres pg_isready -U postgres -d history'` or check `docker compose logs postgres`.
- **Vagrant cannot find the network bridge:** change `BRIDGE` to an adapter name available in VirtualBox.

## Technologies and documentation

Go · FastAPI · PostgreSQL 16 · PGMQ · HSTORE · RabbitMQ · Redis · Docker Compose · Vagrant · VirtualBox

More: [backend modes](docs/BROKER_MODE.md), [Vagrant and mode switching](docs/VAGRANT_BROKER_MODE.md), and the [DataFetcher guide](DataFetcher/README.md).

### Налаштування GCP monitoring

Кореневий `monitoring.json` — спільний конфіг Terraform та Ansible для
моніторингу. `config/config.json` містить параметри застосунку, Terraform
інфраструктуру та GCP deployment view для Ansible. AWS application rollout
використовує окремі dynamic inventory, SSM, ECR і Secrets Manager шляхи.

| Секція в `monitoring` | Що налаштовує |
| --- | --- |
| `enabled` | Створення ресурсів моніторингу та роботу агента |
| `notification` | Увімкнення email-каналу, його назву й адресу |
| `metrics` | Набір метрик, фільтри, scope, пороги, масштаб, назви й увімкнення алертів |
| `utilization_alert` | Спільні умови алертів метрик: порівняння, тривалість, агрегацію, trigger, auto-close, текст інструкції |
| `uptime_check` | Увімкнення HTTP/HTTPS перевірки, назву, шлях, порт, TLS, timeout, період, регіони й очікуваний клас статусу |
| `uptime_alert` | Увімкнення й назву алерта доступності, кількість невдалих перевірок, тривалість, агрегацію й інструкцію |
| `dashboard` | Увімкнення, назву, колонки, тип графіків, період агрегації, порядок widgets, підписи й HTTPS показники |
| `agent` | Увімкнення Ops Agent, дозвіл запису логів та його повний конфіг метрик/логів |
| `aws` | Налаштування AWS monitoring: увімкнення, email та поріг CPU |
| `gcp` | GCP-specific uptime host, якщо треба перевизначити адресу UI |

Наприклад, `metrics.vm_cpu.threshold: 0.7` задає поріг CPU 70%; при зміні порогу
оновіть також `alert_name`, якщо в назві вказаний відсоток. `scale` перетворює поріг
на одиниці метрики: CPU має `1`, agent disk/memory — `100`.
`alert_enabled: false` прибирає лише відповідну policy, `enabled: false` у метриці
прибирає також її графіки. Видалення widget з dashboard не вимикає alert.
`widgets[].metric` посилається на ключ у `metrics` або `uptime` для HTTPS.
`type` вибирає `line`, `bar` (стовпчики з накопиченням), `pie`, `donut` або
`scorecard`. Поля `x`, `y`, `width`, `height` розташовують віджети в mosaic сітці
із `dashboard.columns` колонок. `service` обмежує віджет конкретною VM.
`filter` у widget перевизначає лише фільтр графіка, не alert policy;
`reducer`/`group_by_fields` задають агрегацію, `unit` — одиниці показу.
Scorecard має один результуючий ряд; `upper_bound` задає верхню межу gauge,
`threshold` і `threshold_direction` — поріг індикації. Для стовпчикових графіків
пам’яті `show_threshold: false`; вони показують лише `state="used"` у відсотках.
Кругові діаграми використовують абсолютні bytes та сумують їх між VM за станом;
вони показують середній розподіл за вибраний період. Не складайте відсотки
зайнятості різних VM в одну кругову діаграму.
`widgets[].legend_template` задає підпис серії; для VM використовується
`${vm_name}`, щоб показувати лише назву VM без числового ID. Terraform формує окремий
набір даних для кожної GCP VM з її назвою з `instances` у спільному конфізі та точним фільтром instance_id. Scopes `vm`, `agent`, `sql`
автоматично обмежують фільтр VM проєкту, application VM або керованим Cloud SQL;
SQL метрики автоматично пропускаються без managed SQL. `filter` містить решту
Monitoring filter, зокрема тип метрики й фільтри labels.

Поточний dashboard містить 4 числові gauge-картки, CPU/диск у часі, кругові
діаграми RAM і основних дисків та 4 стовпчикові графіки використаної RAM. Основний диск
обмежений `/dev/sda1`, щоб boot/loop розділи не спотворювали картину. Cloud SQL
прибрано лише з dashboard; усі 6 alert policies та HTTPS check залишаються.
Збір логів поки вимкнений. Для його ввімкнення задайте `agent.write_logs: true`
(Terraform додасть Logging API та scoped `logWriter` для application accounts)
і налаштуйте `agent.config.logging` receivers/pipelines. Наприклад, для системних
логів задайте `agent.config.logging.service.pipelines.default_pipeline.receivers`
як `["syslog"]`. Для Docker/app логів потрібні власні file receivers і processors.
`agent.config` безпосередньо перетворюється в YAML Ops Agent; синтаксис receivers,
processors та pipelines описаний в [офіційній документації Google](https://docs.cloud.google.com/monitoring/agent/ops-agent/configuration).
Це налаштування збору логів; нові log-based alert policies тут не створюються.

`make validate` локально перевіряє обидва JSON і посилання widgets.
Перед застосуванням перегляньте Terraform plan. Зміни ресурсів, IAM та policies
застосовуються Terraform; зміни `agent.config` — через Ansible prepare або
`ansible/playbooks/monitoring.yaml`. Для ввімкнення логів спочатку застосуйте
Terraform, потім конфіг агента. Вимкнення агента через JSON та Ansible зупиняє
встановлений сервіс. Вимкнення компонентів у Terraform видаляє відповідні ресурси,
тому такі зміни потрібно перевіряти в plan.

### AWS infrastructure

The [combined Terraform root](terraform/README.md) includes network, security
groups, EC2/SSM IAM, ECR, secret containers, optional RDS and basic CloudWatch
alarms alongside GCP resources. The original AWS state remains in ignored
`.deploy/legacy-terraform/aws/terraform.tfstate` as rollback evidence after its
resources were added to the combined GCS state. There is no separate maintained AWS root.
AWS deploy uses `make deploy-aws`; RDS routing and domain TLS still need
provider-specific configuration.
