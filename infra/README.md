# Спільний Terraform для AWS та GCP

`terraform/` — один root module і один GCS backend для обох хмар. Хмару
визначає кожна VM, тому один plan може містити AWS та GCP одночасно.
Стани наявних GCP та AWS ресурсів об’єднані в GCS backend; деталі й резервні
копії описані в [записі міграції](MIGRATION.md). Перед будь-яким apply
потрібно переглянути свіжий автентифікований plan. Локальні перевірки
не змінюють state або інфраструктуру. `terraform/` — єдина підтримувана
точка входу; окремих root для AWS та GCP немає. Попередні робочі каталоги
збережені лише у приватному ignored архіві `.deploy/legacy-terraform/`.
Вони не призначені для запуску plan/apply. Bootstrap розташований у
[`terraform/bootstrap`](bootstrap/README.md).

## Конфігурація

[`config/config.json`](../config/config.json) містить усі несекретні параметри:

- `defaults.cloud` — хмара для VM без власного `cloud`;
- `clouds.gcp` / `clouds.aws` — мережа, розташування, compute defaults й
  application resources конкретної хмари;
- `instances` — усі VM з обох хмар, з унікальними ключами;
- `instances.*.groups` — необов'язкові логічні групи Ansible для VM;
- `instances.*.role` — необов'язкова мережева роль VM: у GCP вона стає
  network tag `<role>-service`, в AWS — Security Group, і саме її називають
  `network_flows`. За замовчуванням — назва профілю, далі `resource_key`, далі ключ VM;
- `bastion` — спільні `size`, `os`, `boot_disk` бастіона для всіх хмар;
  `clouds.<cloud>.compute.bastion` містить лише специфічне для хмари і може їх перевизначити;
- `ports`, `deployment`, `application` — спільні параметри застосунку й
  розгортання.
- необов'язковий `clouds.gcp.dns` / `clouds.aws.dns` — посилання на вже
  створену DNS-зону та записи, що вказують на публічну або приватну адресу VM.
  Якщо цих секцій немає, DNS-записи не створюються.

`monitoring.json` окремо містить налаштування моніторингу. Вміст секретів не
зберігається у жодному з конфігів.

Опційний DNS приклад із фіктивним доменом:

```json
{
  "clouds": {
    "gcp": {
      "dns": {
        "managed_zone": "TODO-existing-cloud-dns-zone",
        "records": {
          "ui": {
            "name": "ui.example.test.",
            "role": "ui",
            "source": "public_ip",
            "ttl": 300
          }
        }
      }
    }
  }
}
```

`managed_zone` або `hosted_zone_id` має вказувати на наявну зону; цей модуль
створює лише DNS records. `source` — `public_ip` або `private_ip`, а `role`
має відповідати ключу VM. Імена записів задаються повністю та закінчуються
крапкою. Приватні адреси дозволені лише в приватній DNS-зоні; Terraform
перевіряє тип наявної зони перед створенням запису.

Скорочений приклад секції VM:

```json
{
  "defaults": { "cloud": "gcp" },
  "instances": {
    "worker": {},
    "history": {
      "size": "medium",
      "ip_index": 14,
      "zone": "europe-west4-b",
      "boot_disk": { "size_gb": 25, "type": "ssd" }
    },
    "remote": {
      "cloud": "aws",
      "size": "medium",
      "data_disks": {
        "data": { "size_gb": 50 },
        "backup": { "size_gb": 100, "device_name": "/dev/sdg" }
      }
    }
  }
}
```

Повний файл також повинен містити `clouds`; приклад вище показує лише
частину, яку зазвичай редагують.

`size`, `os` і тип диска — це **слова, не залежні від хмари**. Кожна хмара має
свій словник: `clouds.<cloud>.compute.sizes` (`small` → `e2-small` / `t3.small`),
`images` (`ubuntu-24.04` → образ GCP / фільтр AMI) і `disk_types`
(`standard` → `pd-standard` / `gp3`). Тому VM переноситься в іншу хмару одним
полем `"cloud": "aws"`. `ip_index` — номер хоста в підмережі VM
(`cidrhost(subnet, ip_index)`), а не фіксована адреса; так само задаються
бастіон GCP і внутрішні load balancer. Для AWS `os` — ключ у
`clouds.aws.compute.images`: Terraform знаходить найновіший AMI за власником,
шаблоном назви й архітектурою. AMI використовується для нових VM; оновлення
вже створених VM потребує окремо погодженого rollout.

Порядок обчислення: VM cloud → дефолти обраної хмари → перевизначення VM.
`size`, `os`, `ip_index`, `region`, `zone`, `subnet`, `public_ip` можна задавати
на рівні VM. `boot_disk` об'єднується окремо за полями, а не замінюється цілком.
`data_disks` — словник додаткових дисків: його кількість записів визначає
кількість дисків. Дефолти додаткового диска — 20 GiB, `pd-standard` для GCP
або `gp3` для AWS. Диски створюються та підключаються. Якщо вказати
`mount_path`, Ansible створить файлову систему, лише коли на диску її ще немає,
і змонтує диск за UUID. Без `mount_path` диск не форматується й не монтується.
Persistent disks/EBS та VM захищені `prevent_destroy`.

`groups` додає логічні групи до GCP/AWS Ansible inventory (наприклад
`k3s_servers`). `role` окремо визначає мережеву ідентичність VM для firewall;
так інвентарні групи не змінюють правила доступу. Для GCP роль стає network tag
`<role>-service` (приватні VM також отримують `internal-service`, що дозволяє
SSH від Bastion), для AWS створюється Security Group. Міжсервісні правила
(`network_flows`) та публічний доступ до UI прив'язуються до ролей.
Назви `groups` мають відповідати формату Ansible group; вбудовані групи
Ansible, сервісів та ОС зарезервовані.

Додаткові GCP-поля: `name`, `static_public_ip`,
`attach_service_account`, `startup`. Для AWS `name` задає Name tag;
без нього залишається `datamonitor-<resource_key>`. `public_ip=true` для AWS
потрібно поєднувати з public subnet; web ingress штатно прив'язаний до `ui`.
Довільні standalone AWS VM доступні через SSM за наявності агента в образі.
AWS service security groups дозволяють внутрішній трафік у VPC та вихідний
TCP 80/443; додаткові потрібні напрямки слід описати явно.
Нова GCP VM без власного account використовує `attach_service_account=false`;
для власного секрету й account сервіс додається до верхньорівневої мапи `services`;
імена секрету/account за замовчуванням `datamonitor-<service>-env` і `datamonitor-<service>`
(інші шаблони можна задати в необов'язковому `clouds.gcp.secret_manager.service_naming`).
Налаштування Cloud SQL, яких немає в `config.json` (edition, тип диска, backup тощо),
беруться з defaults модуля `modules/database/gcp`.
Розмір керованої БД задається словом `size` (`micro`/`small`/`medium`), як і для VM:
модуль `database/gcp` перекладає його в tier Cloud SQL, `database/aws` — у клас RDS.

Доступи також задаються словами, а не ролями хмари. `services.<name>.permissions`
(`read_images`, `connect_database`) визначає права service account/IAM role сервісу;
сервіс завжди читає власний секрет. Спільна ідентичність K3s-нод отримує
`permissions` (додатково `write_logs`, `write_metrics`) та `secrets` (сервіси, чиї
секрети потрібні подам) з профілів `k3s-server`/`k3s-worker`. Ролі GCP і політики
AWS для кожного слова визначені в модулях; для звичайної VM ці поля заборонені.

Початковий YAML зберігає **п'ять наявних GCP і чотири AWS VM**, їхні
поточні параметри та назви ресурсів. AWS-записи `aws-fetcher` тощо мають
`resource_key: fetcher`: це зберігає старий ключ AWS-ресурсу при об'єднанні
простору імен. Для нових VM поле не потрібне. Ключі `resource_key` повинні бути
унікальними всередині кожної хмари. Явно описані VM у спільному root створюються
незалежно від режиму application backend; перемикання backend саме їх не видаляє.

## Модулі та залежності

Root викликає `vm-config` для нормалізації provider/resource key та VM
параметрів за правилом VM → provider defaults → загальний fallback, потім функціональні
`network`, `firewall` і `compute`. Outputs Terraform містять приватні IP,
внутрішні DNS-імена провайдерів, логічні групи VM і налаштовані DNS record names
разом із наявними ID та публічними IP. GCP inventory Ansible і далі знаходить запущені VM через cloud
inventory plugin, а не читає збережений Terraform output.

Ресурси застосунку теж ідуть через диспетчери, по одному виклику на тему:
`secrets`, `registry`, `database`, `access`, `monitoring`. Root передає кожному
`gcp = {...}` та/або `aws = {...}` або `null`, якщо в цій хмарі ресурс не потрібен.
Тому нова хмара (наприклад Azure) додає лише дочірній модуль `azure/` і вхід
`azure` у диспетчері, а не нові блоки в `main.tf`. Старі адреси `module.gcp_*`
та `module.aws_*` перенесено блоками `moved` у `moved.tf`.

Усередині кожного диспетчера
є статичні виклики реалізацій AWS/GCP: Terraform не обирає provider рядком.
Мережі/subnets і правила доступу передаються compute через outputs/inputs.
Мережа створюється у хмарі з VM; наявний managed Cloud SQL утримує потрібну
GCP-мережу навіть без GCP VM. По одному Bastion створюється лише у хмарах, де
є VM. У GCP він доступний через IAP, в AWS — через Systems Manager. Якщо VM є
в обох хмарах і `intercloud.enabled=true`, Bastion-и стають Tailscale subnet
routers, а `intercloud-routes` додає приватні маршрути через їхні IP/ENI.
Firewall дозволяє лише TCP-порти з `intercloud.allowed_ports`. Для однієї
активної хмари міжхмарні routes і Tailscale не створюються. Використовуються
наявні managed NAT; власних NAT VM не додано.

`application_resources: true` утримує наявні secrets, IAM, registries та
monitoring незалежно від розміщення VM. Ці ресурси потрібні для збереження
наявної інфраструктури. Не вимикай цей параметр як спосіб перемістити VM:
це окрема зміна ресурсів, яку потрібно перевіряти у plan. Cloud SQL додатково
має власний `managed` та захист від видалення.
Навіть із `application_resources: false` AWS VM отримує власні IAM profile та
secret container; це локальні залежності VM, зокрема для доступу через SSM.

У цій версії підтримується **один регіон на хмару**, різні зони в ньому.
GCP VM zone має належати регіону subnet; AWS zone — збігатися із зоною
обраної subnet. `region` VM перевіряється проти provider region і не ігнорується.
Для кількох AWS-регіонів потрібні явні provider aliases та відповідні
регіональні мережі. Див. [модель provider configuration Terraform](https://developer.hashicorp.com/terraform/language/block/provider).

GCP monitoring приймає public endpoint UI з обох хмар або явний
`monitoring.gcp.uptime_host` у `monitoring.json`; відсутні VM не формують некоректних
dashboard queries. Перенесення VM саме по собі не робить застосунок працездатним
між приватними мережами двох хмар.

### Bastion та приватний зв'язок AWS–GCP

Для змішаного розгортання створи окремий Tailscale auth key для
`tag:datamonitor-router` і збережи його `SecretString` у секретах, зазначених у
`clouds.gcp.compute.bastion.auth_secret_id` та
`clouds.aws.compute.bastion.auth_secret_name`. Секрети мають існувати до plan;
їхні значення не зберігаються в Git або Terraform state. GCP Bastion отримує
`secretAccessor` лише до свого секрету, AWS Bastion — `GetSecretValue` лише до
свого. Bastion-и вмикають IP forwarding і оголошують приватні CIDR.

У наявній tailnet policy додай tag owner, auto-approver routes і grants для
CIDR підмереж та TCP-портів з `intercloud.allowed_ports`. Не створюй
`tailscale_acl` без повної міграції policy: цей ресурс замінює весь документ
політики. Наприклад, для поточних CIDR треба додати до наявного JSON policy
такі ключі/правила (об'єднай елементи з наявними масивами, не замінюй весь файл):

```json
{
  "tagOwners": {
    "tag:datamonitor-router": ["autogroup:admin"]
  },
  "autoApprovers": {
    "routes": {
      "10.10.0.0/24": ["tag:datamonitor-router"],
      "10.20.0.0/24": ["tag:datamonitor-router"]
    }
  },
  "grants": [
    { "src": ["10.10.0.0/24"], "dst": ["10.20.0.0/24"], "ip": ["tcp:8000", "tcp:5432", "tcp:5672", "tcp:6379"] },
    { "src": ["10.20.0.0/24"], "dst": ["10.10.0.0/24"], "ip": ["tcp:8000", "tcp:5432", "tcp:5672", "tcp:6379"] }
  ]
}
```

CIDR-и й дозволені порти policy мають відповідати `clouds.*.network`,
`clouds.aws.network.private_subnets` та `intercloud.allowed_ports`. До
auto-approval Tailscale admin має вручну схвалити оголошені CIDR у консолі.

AWS CIDR змінено з `10.10.0.0/16` на `10.20.0.0/16`, бо старий AWS VPC
перекривав GCP `10.10.0.0/24`. Це **міграція мережі**, а не безпечна зміна
параметра: вона може вимагати нового VPC/subnets і перенесення VM. Не застосовуй
plan напряму до наявного state; спершу сплануй staged network migration і
перевір заміни та ресурси під `prevent_destroy`.

### Azure

Третя хмара задається `clouds.azure`, а VM потрапляє туди полем `"cloud": "azure"`
(у конфігу — `azure-fetcher` з `resource_key: fetcher`). Слова `size`/`os`/диск
перекладаються словником `clouds.azure.compute` так само, як для GCP/AWS.

Що створюється (кожна тема — дочірній модуль `azure/` у своєму диспетчері):

- `network/azure` — resource group, VNet і підмережа VM (default outbound access,
  без платного NAT gateway);
- `firewall/azure` — application security group на кожну роль і NSG на підмережі VM:
  `network_flows` стають правилами між групами (у flow можна обмежити
  `"clouds"`), SSH до бастіона — лише з `azure_admin_cidrs`, решта трафіку VNet
  заборонена (вбудоване `AllowVnetInBound` перекрито);
- `compute/azure` — VM зі статичною приватною адресою (`ip_index`), system-assigned
  identity; бастіон має публічну IP, а cloud-init переносить SSH на `ports.bastion_ssh`;
- `secrets/azure` — Key Vault (RBAC), оператору — Secrets Officer;
- `registry/azure` — ACR Basic без admin-користувача;
- `database/azure` — PostgreSQL Flexible Server лише з приватним доступом у власній
  невеликій VNet (`database.cidr`) у регіоні `database.region`, з'єднаній з VNet VM
  через peering; private DNS-зона прив'язана до обох мереж; `size` → SKU, пароль
  адміністратора — у Key Vault;
- `access/azure` — ролі для identity VM: Key Vault Secrets User, AcrPull для `read_images`.

Квота пробної підписки — 4 vCPU на регіон: бастіон `micro` (Standard_B2ats_v2) +
одна VM `small` (Standard_B2als_v2). У `westeurope` B-серія для пробної підписки
недоступна, тому регіон VM — `swedencentral`. PostgreSQL пробна підписка там
створити не може (`RegionalAllocationFailed` у всіх зонах), а в `northeurope` і
`polandcentral` може — тому база в `northeurope`. Провайдери ресурсів (`Microsoft.Compute`,
`Network`, `KeyVault`, `DBforPostgreSQL`, `ContainerRegistry`, `Storage`,
`ManagedIdentity`) реєструються один раз: `az provider register --namespace ...`.

Операторські параметри (не в `config.json`): `azure_admin_cidrs` (ваша адреса для SSH),
`azure_admin_user`, `azure_ssh_public_key_file`. Підключення:
`ssh -J datamonitor@<bastion_public_ip>:<ports.bastion_ssh> datamonitor@<private_ip>`
(значення — у `terraform output azure`).

## Перевірки та команди

```bash
make setup
make tf-init-local
make config-validate
make test               # офлайн: pytest для валідатора і terraform test для vm-config
make tf-validate
# Після автентифікації до обох хмар:
make tf-plan TF_ARGS='-var-file=/absolute/path/operators.tfvars.json'
```

Провайдер AWS працює лише в акаунті `clouds.aws.account_id`
(`allowed_account_ids`); `-var=expected_account_id=...` перевизначає його.

Персональні значення (хто має доступ через IAP і хто публікує образи) не
зберігаються в `config.json`: скопіюйте `terraform/operators.auto.tfvars.json.example`
у `terraform/operators.auto.tfvars.json` (ігнорується git) і впишіть свої акаунти.

`tf-init-local` використовує `init -backend=false`, `tf-validate` — fmt/validate.
`tf-plan` зберігає plan у `/tmp/datamonitor.tfplan`; apply-цілі в Make немає.
Файли credentials, state, tfvars і plans не комітяться.

Terraform та Ansible мають окремі межі змін. `make tf-plan` спочатку перевіряє
повний `config/config.json` схемою `config/config.schema.json`, потім читає
`config/config.json` і не запускає Ansible. `make deploy` читає
спільні settings та GCP-дані з цього ж конфігу,
перевіряє/готує release, перевіряє існування всіх налаштованих GCP VM та
запускає лише зупинені; після цього site playbook
розгортає застосунок. Він не виконує Terraform apply. Спочатку переглянь
інфраструктурний plan та окремо застосуй погоджені зміни, потім запускай
Ansible. Повний порядок і джерела конфігурації описані в кореневому
[`README.md`](../README.md#terraform--ansible-handoff).

Локально перевірено 18 native mock-plan сценаріїв: дефолтні GCP/AWS,
одночасне розміщення, standalone VM, AWS public subnet та друга зона,
перевизначення образу/типу/зони, часткові disk overrides, кілька дисків,
порожній набір VM, збереження SQL/IAM без VM та monitoring з UI в AWS.
Невідома хмара/поле, неправильна зона/регіон і дубльовані disk device names
відхиляються. Fixtures залишено у `/tmp`; тимчасовий каталог `.checks` після перевірки прибрано. Python-тестів
у репозиторій не додано. Це не live API plan і не перевірка роботи застосунку.

`make deploy` та `make configure` — GCP workflow.
Для discovery AWS VM доступні `make configure-aws` та `make inventory-aws`;
вони використовують `amazon.aws.aws_ec2` і SSM connection. Для них потрібні
`clouds.aws.ansible.ssm.bucket_name`, AWS credentials на controller, AWS CLI
та Session Manager Plugin. S3 bucket має бути приватним і з вимкненим versioning (suspended не підходить);
Ansible transfer просить AES256 encryption. Повний AWS rollout запускається через
`make deploy-aws`; зараз він підтримує контейнерну БД, ECR та Secrets Manager.
RDS app routing і domain TLS не реалізовані в AWS playbooks.
Terraform, Ansible та bootstrap читають один `config/config.json` для application
та infrastructure settings. Моніторинг залишається в окремому `monitoring.json`.
GCP і AWS мають окремі deploy-команди та release manifests. Не запускай GCP
deploy для AWS-only або mixed topology. AWS deployment потребує
`clouds.aws.account_id`, приватного S3 transfer bucket, запущених SSM Agent на
VM і AWS credentials на controller.
