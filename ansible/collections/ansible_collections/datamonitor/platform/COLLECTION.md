# Data Monitor platform collection

Every role of the project lives here and is called by its full name
(`datamonitor.platform.<role>`). Each role documents its inputs in
`meta/argument_specs.yml`; Ansible checks them when the role runs and
`ansible-doc -t role datamonitor.platform.<role>` prints them.

| Group | Roles |
|---|---|
| Generic building blocks | `common`, `docker`, `connection`, `app_source`, `compose_app`, `http_service`, `secret_access`, `power`, `ops_agent`, `aws_cli`, `data_disks` |
| Project configuration | `config`, `validate`, `inventory` |
| Releases | `images`, `release_manifest`, `registry_access` |
| VM services (Docker Compose) | `bastion`, `postgres`, `fetcher`, `history`, `ui` |
| Kubernetes | `k3s`, `k8s_app` |

Project setup and deployment instructions are in the
[repository README](https://github.com/ua-academy-projects/uzhorod-dream-team/blob/dmytro/btc-eth-price-analyzer/README.md).
