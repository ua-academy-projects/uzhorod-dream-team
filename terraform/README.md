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
      "machine_type": "e2-medium",
      "zone": "europe-west4-b",
      "boot_disk": { "size_gb": 25 }
    },
    "remote": {
      "cloud": "aws",
      "machine_type": "t3.medium",
      "data_disks": {
        "data": { "size_gb": 50 },
        "backup": { "size_gb": 100, "device_name": "/dev/sdg" }
      }
    }
  }
}
```

Повний файл також повинен містити `clouds`; приклад вище показує лише
частину, яку зазвичай редагують. AWS AMI регіональний: перевір його
наявність, власника, архітектуру та SSM Agent перед розгортанням.

Порядок обчислення: VM cloud → дефолти обраної хмари → перевизначення VM.
`image`, `machine_type`, `region`, `zone`, `subnet`, `public_ip` можна задавати
на рівні VM. `boot_disk` об'єднується окремо за полями, а не замінюється цілком.
`data_disks` — словник додаткових дисків: його кількість записів визначає
кількість дисків. Дефолти додаткового диска — 20 GiB, `pd-standard` для GCP
або `gp3` для AWS. Диски створюються та підключаються; форматування й mount
залишаються завданням налаштування ОС. Persistent disks/EBS та VM захищені
`prevent_destroy`.

Додаткові GCP-поля: `name`, `network_ip`, `tags`, `static_public_ip`,
`attach_service_account`, `startup`. Для AWS `name` задає Name tag;
без нього залишається `datamonitor-<resource_key>`. `public_ip=true` для AWS
потрібно поєднувати з public subnet; web ingress штатно прив'язаний до `ui`.
Довільні standalone AWS VM доступні через SSM за наявності агента в образі.
Нова GCP VM без власного account використовує `attach_service_account=false`;
для доступу до власного секрету потрібно описати account у `secret_manager.services`.
Без явних tags вона отримує `internal-service`, що дозволяє SSH від Bastion.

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

Усередині кожного
є статичні виклики реалізацій AWS/GCP: Terraform не обирає provider рядком.
Мережі/subnets і правила доступу передаються compute через outputs/inputs.
Мережа створюється у хмарі з VM; наявний managed Cloud SQL утримує потрібну
GCP-мережу навіть без GCP VM. Правила між сервісами створюються лише там,
де відповідні endpoints є в одній хмарі. Міжхмарних VPN/routes тут немає.
Використовуються наявні managed NAT; власних NAT VM не додано.

`application_resources: true` утримує наявні secrets, IAM, registries та
monitoring незалежно від розміщення VM. Ці ресурси потрібні для збереження
наявної інфраструктури. Не вимикай цей параметр як спосіб перемістити VM:
це окрема зміна ресурсів, яку потрібно перевіряти у plan. Cloud SQL додатково
має власний `managed` та захист від видалення. Наявні Bastion/IAP збережені;
автоматичне створення Bastion у кожній хмарі відкладене.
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

## Перевірки та команди

```bash
make setup
make tf-init-local
make config-validate
make tf-validate
# Після автентифікації до обох хмар:
make tf-plan TF_ARGS='-var-file=/absolute/path/operators.tfvars.json -var=expected_account_id=704475327413'
```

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
та Session Manager Plugin. Повний AWS rollout запускається через
`make deploy-aws`; зараз він підтримує контейнерну БД, ECR та Secrets Manager.
RDS app routing і domain TLS не реалізовані в AWS playbooks.
Terraform, Ansible та bootstrap читають один `config/config.json` для application
та infrastructure settings. Моніторинг залишається в окремому `monitoring.json`.
GCP і AWS мають окремі deploy-команди та release manifests. Не запускай GCP
deploy для AWS-only або mixed topology. AWS deployment потребує
`clouds.aws.account_id`, приватного S3 transfer bucket, запущених SSM Agent на
VM і AWS credentials на controller.
