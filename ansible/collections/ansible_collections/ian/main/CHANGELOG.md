# Changelog of ian.main

## 1.0.0

- Inventory of GCP, AWS and Azure VMs, roles `common`, `bastion`, `k3s`, `monitoring`, playbook `ian.main.site`.
- Clusters outside GCP read the secrets and pull the images through Workload Identity Federation (`k3s/tasks/wif.yml`).
- The role `k3s` is split: the new role `platform` installs the charts, the platform and osm from localhost, for k3s and GKE (with
  Traefik and the kubeconfig of GKE). Its variables are `platform_*`; helm and helm-diff are needed on the machine running ansible.
- Traefik is a release of `kubernetes.helm_charts` for both engines: the role `k3s` disables the one k3s ships, the role `platform`
  merges the values of the engine (`templates/traefik`). `platform_traefik_version` is gone.
- The inventory leaves out the nodes of GKE.
- The role `platform` writes the kubeconfig of AKS too (`tasks/kubeconfig_<cloud>.yml`, needs `az` and `kubelogin`) and has the
  values of Traefik for it (`templates/traefik/azure.yaml.j2`).
- GKE with the database in another cloud: the role `platform` installs `ip-masq-agent` (`tasks/ip_masq.yml`).
- EKS: the role `platform` writes its kubeconfig (`tasks/kubeconfig_aws.yml`, needs `aws`; tokens as `platform_aws_role_arn`) and
  checks the AWS credentials in the preflight; the inventory leaves out the nodes of EKS (tag `node_pool`).
- EKS: the role `platform` installs the AWS Load Balancer Controller (`platform_aws_lbc_version`) right before Traefik and has the
  values of Traefik for it (`templates/traefik/aws.yaml.j2`: an NLB with the Elastic IP of Terraform).
- Inventory: AWS hosts carry only `ec2_tags` (`use_deprecated_tags: false`, no deprecation warning on every run); `awscrt` in
  `requirements.txt` for the credentials of `aws login`.
