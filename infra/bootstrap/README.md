# Початкова підготовка project та Terraform backend

bootstrap.sh готує project/billing за конфігом, API, terraform-deployer account,
його права та GCS state bucket. Наявні ресурси й локальний ключ використовуються
повторно. Ключ, terraform.env.sh, backend.hcl і .credentials/ виключені з Git.

Bootstrap читає єдиний `config/config.json`: спільні параметри — з кореня,
GCP та bootstrap налаштування — із секції `clouds.gcp`.

Потрібні Bash, jq та gcloud. Для нового середовища, із кореня репозиторію та
з адміністративного account:

```bash
gcloud auth login
bash terraform/bootstrap/bootstrap.sh
source terraform/bootstrap/terraform.env.sh
```

Наявний `backend.hcl` указує на спільний GCS state нового root. Стани GCP та AWS
вже об'єднані; див. [запис міграції](../MIGRATION.md). Не запускайте
`init -migrate-state` зі старих root: ця команда не об'єднує state й може
переключити backend на інший state.

Для локальної перевірки конфігурації використовуйте:

```bash
terraform -chdir=terraform init -backend=false
terraform -chdir=terraform validate
```

Підключення до наявного GCS backend на новому controller:

```bash
terraform -chdir=terraform init -backend-config=bootstrap/backend.hcl
```

Bootstrap не запускає VM, application deployment, Cloud SQL
створення чи private-service peering. Це належить Terraform та Ansible collection.

Наявний Cloud SQL і private services access уже перебувають у Terraform state.
Для нового середовища ресурси створює модуль `database/gcp`. Якщо потрібно підключити
інші наявні ресурси до нового state, спочатку виконайте явний `terraform import`
і перегляньте plan перед apply. Автоматичних import/moved блоків у коді немає.

Постійні права terraform-deployer не розширювалися для цього переходу. Import/API/IAM
міграція може потребувати активного адміністраторського account і тимчасового
GOOGLE_OAUTH_ACCESS_TOKEN; не друкуйте token та не додавайте його в конфіг чи Git.
