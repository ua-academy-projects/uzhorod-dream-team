SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
.DEFAULT_GOAL := help
.NOTPARALLEL:

VENV := $(CURDIR)/.venv
CONFIG_PYTHON ?= $(if $(wildcard $(VENV)/bin/python),$(VENV)/bin/python,python3)
export DATAMONITOR_ROOT := $(CURDIR)
export DATAMONITOR_CONFIG := $(CURDIR)/config.json
export ANSIBLE_CONFIG := $(CURDIR)/ansible/ansible.cfg
PLAYBOOK := $(VENV)/bin/ansible-playbook
PLAYBOOKS := $(CURDIR)/ansible/playbooks
INVENTORY ?= $(CURDIR)/.deploy/inventory.gcp.yaml
AWS_INVENTORY ?= $(CURDIR)/.deploy/inventory.aws_ec2.yml
# Playbooks that run on the controller only (build, start, inventory generation).
LOCAL_PLAYBOOK = $(PLAYBOOK) -i localhost, -e ansible_python_interpreter=$(VENV)/bin/python -e 'deployment_inventory=$(INVENTORY)'
AWS_LOCAL_PLAYBOOK = $(PLAYBOOK) -i localhost, -e ansible_python_interpreter=$(VENV)/bin/python -e deployment_cloud=aws -e 'deployment_inventory=$(AWS_INVENTORY)'
# A release is the last commit that changed DataFetcher/; documentation-only commits don't count.
APP_COMMIT := $(shell git log -1 --format=%H -- DataFetcher ':(exclude)DataFetcher/**/*.md' ':(exclude)DataFetcher/*.md')
RELEASE ?= $(CURDIR)/.deploy/releases/$(APP_COMMIT).json
AWS_RELEASE ?= $(CURDIR)/.deploy/releases/$(APP_COMMIT)-aws.json
TF := terraform -chdir=$(CURDIR)/infra
# Terraform resolves every VM once (modules/vm-config); Ansible reads the result.
RESOLVED := $(CURDIR)/.deploy/resolved.json
RESOLVE_TF := terraform -chdir=$(CURDIR)/infra/resolve
CONFIG_FILE ?= $(CURDIR)/config.json
TF_ARGS ?=
TF_PLAN ?= /tmp/datamonitor.tfplan
# The cluster engine (config.json kubernetes.engine): K3s needs its VMs running, a
# managed cluster only the bastion that reaches its private API.
KUBE_ENGINE := $(shell python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("kubernetes", {}).get("engine", ""))' '$(CONFIG_FILE)' 2>/dev/null)
KUBE_GROUPS := $(if $(filter managed,$(KUBE_ENGINE)),bastion,k3s_servers:k3s_workers)
KUBE_START_GROUPS := $(if $(filter managed,$(KUBE_ENGINE)),["bastion"],["k3s_servers", "k3s_workers"])

.PHONY: help setup test resolve validate config-validate configure configure-aws start start-aws build build-aws deploy deploy-ui deploy-aws k3s traefik deploy-k8s runbook inventory inventory-all inventory-aws tf-init-local tf-validate tf-plan

help:
	@echo 'make tf-init-local — initialize the combined AWS/GCP Terraform without backend access'
	@echo 'make tf-validate   — format/schema checks for the combined AWS/GCP Terraform'
	@echo 'make config-validate — validate config.json against its JSON Schema'
	@echo 'make test       — offline tests: config validator (pytest), VM resolver and root plans with mocked providers (terraform test)'
	@echo 'make tf-plan       — validate config, then save a combined plan; TF_ARGS accepts variable flags'
	@echo 'make setup      — install local Ansible dependencies once'
	@echo 'make deploy     — build/reuse the release, start VMs, deploy all services'
	@echo 'make deploy-ui  — build/reuse the release, start VMs, update UI only'
	@echo 'make deploy-aws — build/reuse AWS images, start configured AWS VMs and deploy through SSM'
	@echo 'make resolve    — resolve VMs from config.json into .deploy/resolved.json (offline; other targets run it when needed)'
	@echo 'make validate   — check app/infrastructure and monitoring configuration locally'
	@echo 'make configure  — validate config and generate the dynamic inventory source'
	@echo 'make configure-aws — validate config and generate AWS EC2/SSM inventory'
	@echo 'make start      — start existing stopped VMs'
	@echo 'make start-aws  — start existing stopped AWS VMs'
	@echo 'make build      — build/reuse the application release'
	@echo 'make build-aws  — build/reuse the AWS application release (ECR)'
	@echo 'make k3s        — install/upgrade the K3s cluster (join token from Secret Manager)'
	@echo 'make traefik    — install/check Traefik on the cluster (K3s: bundled; GKE/AKS: pinned chart through the bastion)'
	@echo 'make deploy-k8s — build/reuse the release and deploy the application to the cluster (K3s or GKE)'
	@echo 'make runbook RUNBOOK=<name> [ARGS=...] — maintenance playbook from ansible/playbooks/runbooks (os-update, k3s-os-update, fail2ban-unban)'
	@echo 'make inventory  — list running GCP hosts'
	@echo 'make inventory-aws — list running AWS hosts discovered through EC2 inventory'
	@echo 'make inventory-all — one view of running GCP and AWS hosts (groups: cloud_gcp/cloud_aws, roles, os_*)'
	@echo 'make deploy RELEASE=/absolute/path/release.json — deploy an existing release'

setup:
	python3 -m venv "$(VENV)"
	"$(VENV)/bin/python" -m pip install 'ansible-core>=2.20,<2.21' 'jsonschema>=4.18,<5' 'google-auth>=2,<3' 'boto3>=1.34,<2' 'botocore[crt]>=1.34,<2' 'requests>=2.31,<3' 'pytest>=8,<9'
	"$(VENV)/bin/ansible-galaxy" collection install -r $(CURDIR)/ansible/requirements.yaml -p "$(VENV)/collections"

# config.json is local (gitignored); config.example.json is the committed template.
$(CURDIR)/config.json:
	@echo 'config.json is missing: cp config.example.json config.json, then set your GCP project and AWS account.' >&2
	@exit 1

# Offline: the resolve root has no providers and keeps its state under .deploy/.
$(RESOLVED): $(CONFIG_FILE) $(wildcard $(CURDIR)/infra/modules/vm-config/*.tf) $(CURDIR)/infra/resolve/main.tf
	$(CONFIG_PYTHON) $(CURDIR)/scripts/validate_config.py --config "$(CONFIG_FILE)"
	mkdir -p "$(CURDIR)/.deploy"
	$(RESOLVE_TF) init -input=false -reconfigure >/dev/null
	$(RESOLVE_TF) apply -auto-approve -input=false -var 'config_file=$(CONFIG_FILE)' >/dev/null
	$(RESOLVE_TF) output -json ansible > "$@.tmp"
	mv "$@.tmp" "$@"

# Offline: no cloud credentials; runs on the committed example, not on your config.json.
# The root test plans every cluster engine and cloud with mocked providers.
test:
	$(CONFIG_PYTHON) -m pytest -q $(CURDIR)/tests
	terraform -chdir=$(CURDIR)/infra/modules/vm-config init -input=false >/dev/null
	terraform -chdir=$(CURDIR)/infra/modules/vm-config test
	$(CONFIG_PYTHON) $(CURDIR)/scripts/test_configs.py
	$(TF) init -backend=false -input=false >/dev/null
	$(TF) test

resolve:
	rm -f "$(RESOLVED)"
	$(MAKE) --no-print-directory "$(RESOLVED)"

validate: $(RESOLVED)
	$(LOCAL_PLAYBOOK) $(PLAYBOOKS)/validate.yaml

config-validate: $(CONFIG_FILE)
	$(CONFIG_PYTHON) $(CURDIR)/scripts/validate_config.py --config "$(CONFIG_FILE)"

start: $(RESOLVED)
	$(LOCAL_PLAYBOOK) $(PLAYBOOKS)/start.yaml

start-aws: $(RESOLVED)
	$(AWS_LOCAL_PLAYBOOK) $(PLAYBOOKS)/start-aws.yaml

configure: $(RESOLVED)
	$(LOCAL_PLAYBOOK) $(PLAYBOOKS)/configure.yaml

configure-aws: $(RESOLVED)
	$(AWS_LOCAL_PLAYBOOK) $(PLAYBOOKS)/configure-aws.yaml

build: $(RESOLVED)
	$(LOCAL_PLAYBOOK) $(PLAYBOOKS)/build.yaml -e 'build_release_file=$(RELEASE)'

build-aws: $(RESOLVED)
	$(AWS_LOCAL_PLAYBOOK) $(PLAYBOOKS)/build.yaml -e 'build_release_file=$(AWS_RELEASE)'

deploy: $(RESOLVED)
	$(LOCAL_PLAYBOOK) $(PLAYBOOKS)/release.yaml -e 'build_release_file=$(RELEASE)'
	$(PLAYBOOK) -i "$(INVENTORY)" $(PLAYBOOKS)/site.yaml -e '@$(RELEASE)'

deploy-ui: $(RESOLVED)
	$(LOCAL_PLAYBOOK) $(PLAYBOOKS)/release.yaml -e 'build_release_file=$(RELEASE)'
	$(PLAYBOOK) -i "$(INVENTORY)" $(PLAYBOOKS)/wait.yaml --limit ui
	$(PLAYBOOK) -i "$(INVENTORY)" $(PLAYBOOKS)/ui.yaml -e '@$(RELEASE)'

# Prerequisites run in order (.NOTPARALLEL): build the release, start the VMs, discover them.
deploy-aws: build-aws start-aws configure-aws
	$(PLAYBOOK) -i "$(AWS_INVENTORY)" $(PLAYBOOKS)/site.yaml -e deployment_cloud=aws -e '@$(AWS_RELEASE)'

# Maintenance playbooks in ansible/playbooks/runbooks/, e.g.
# make runbook RUNBOOK=fail2ban-unban ARGS='-e ip=203.0.113.7'
RUNBOOK ?=
ARGS ?=
runbook: $(RESOLVED)
	@test -n '$(RUNBOOK)' || { echo 'Set RUNBOOK to one of: $(basename $(notdir $(wildcard $(PLAYBOOKS)/runbooks/*.yaml)))' >&2; exit 2; }
	$(PLAYBOOK) -i "$(INVENTORY)" $(PLAYBOOKS)/runbooks/$(RUNBOOK).yaml $(ARGS)

k3s: $(RESOLVED)
	$(PLAYBOOK) -i "$(INVENTORY)" $(PLAYBOOKS)/wait.yaml --limit 'k3s_servers:k3s_workers'
	$(PLAYBOOK) -i "$(INVENTORY)" $(PLAYBOOKS)/k3s.yaml

# kubectl and helm run on the first K3s server or on the bastion of a managed cluster.
traefik: $(RESOLVED)
	$(PLAYBOOK) -i "$(INVENTORY)" $(PLAYBOOKS)/wait.yaml --limit '$(KUBE_GROUPS)'
	$(PLAYBOOK) -i "$(INVENTORY)" $(PLAYBOOKS)/traefik.yaml

deploy-k8s: $(RESOLVED)
	$(LOCAL_PLAYBOOK) $(PLAYBOOKS)/release.yaml -e 'build_release_file=$(RELEASE)' -e '{"start_groups": $(KUBE_START_GROUPS)}'
	$(PLAYBOOK) -i "$(INVENTORY)" $(PLAYBOOKS)/wait.yaml --limit '$(KUBE_GROUPS)'
	$(PLAYBOOK) -i "$(INVENTORY)" $(PLAYBOOKS)/k8s-app.yaml -e '@$(RELEASE)'

inventory: configure
	"$(VENV)/bin/ansible-inventory" -i "$(INVENTORY)" --graph

inventory-aws: configure-aws
	"$(VENV)/bin/ansible-inventory" -i "$(AWS_INVENTORY)" --graph

# Both dynamic sources at once; deployments still target one cloud at a time.
inventory-all: configure configure-aws
	"$(VENV)/bin/ansible-inventory" -i "$(INVENTORY)" -i "$(AWS_INVENTORY)" --graph

# One infrastructure root; cloud placement is selected for each VM in the YAML.
# Backend initialization is explicit: infra/bootstrap/README.md.
tf-init-local:
	$(TF) init -backend=false

tf-validate: config-validate
	$(TF) fmt -check -recursive
	$(TF) validate

tf-plan: config-validate
	$(TF) plan -var="config_file=$(CONFIG_FILE)" -out="$(TF_PLAN)" $(TF_ARGS)
