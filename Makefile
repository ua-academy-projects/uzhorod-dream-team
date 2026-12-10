SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
.DEFAULT_GOAL := help
.NOTPARALLEL:

VENV := $(CURDIR)/.venv
CONFIG_PYTHON ?= $(if $(wildcard $(VENV)/bin/python),$(VENV)/bin/python,python3)
export DATAMONITOR_ROOT := $(CURDIR)
export DATAMONITOR_CONFIG := $(CURDIR)/config/config.json
export ANSIBLE_CONFIG := $(CURDIR)/ansible.cfg
PLAYBOOK := $(VENV)/bin/ansible-playbook
INVENTORY ?= $(CURDIR)/.deploy/inventory.gcp.yaml
AWS_INVENTORY ?= $(CURDIR)/.deploy/inventory.aws_ec2.yml
LOCAL_PLAYBOOK = $(PLAYBOOK) -i localhost, -e ansible_python_interpreter=$(VENV)/bin/python -e 'deployment_inventory=$(INVENTORY)'
# Documentation-only commits don't create a new application release.
RELEASE ?= $(CURDIR)/.deploy/releases/$(shell git log -1 --format=%H -- DataFetcher ':(exclude)DataFetcher/**/*.md' ':(exclude)DataFetcher/*.md').json
AWS_RELEASE ?= $(CURDIR)/.deploy/releases/$(shell git log -1 --format=%H -- DataFetcher ':(exclude)DataFetcher/**/*.md' ':(exclude)DataFetcher/*.md')-aws.json
TF := terraform -chdir=$(CURDIR)/terraform
# Terraform resolves every VM once (modules/vm-config); Ansible reads the result.
RESOLVED := $(CURDIR)/.deploy/resolved.json
RESOLVE_TF := terraform -chdir=$(CURDIR)/terraform/resolve
CONFIG_FILE ?= $(CURDIR)/config/config.json
TF_ARGS ?=
TF_PLAN ?= /tmp/datamonitor.tfplan
# The K3s join token is vault-encrypted; set K3S_VAULT_ARGS= when ANSIBLE_VAULT_PASSWORD_FILE is exported.
K3S_VAULT_ARGS ?= --ask-vault-pass

.PHONY: help setup test resolve validate config-validate configure configure-aws start start-aws build build-aws deploy deploy-ui deploy-aws k3s deploy-k8s inventory inventory-all inventory-aws tf-init-local tf-validate tf-plan

help:
	@echo 'make tf-init-local — initialize the combined AWS/GCP Terraform without backend access'
	@echo 'make tf-validate   — format/schema checks for the combined AWS/GCP Terraform'
	@echo 'make config-validate — validate config.json against its JSON Schema'
	@echo 'make test       — offline tests: config validator (pytest) and the VM resolver (terraform test)'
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
	@echo 'make build      — build/reuse the application release'
	@echo 'make k3s        — install/upgrade the K3s cluster (asks for the vault password)'
	@echo 'make deploy-k8s — build/reuse the release and deploy the application to K3s'
	@echo 'make inventory  — list running GCP hosts'
	@echo 'make inventory-aws — list running AWS hosts discovered through EC2 inventory'
	@echo 'make inventory-all — one view of running GCP and AWS hosts (groups: cloud_gcp/cloud_aws, roles, os_*)'
	@echo 'make deploy RELEASE=/absolute/path/release.json — deploy an existing release'

setup:
	python3 -m venv "$(VENV)"
	"$(VENV)/bin/python" -m pip install 'ansible-core>=2.20,<2.21' 'jsonschema>=4.18,<5' 'google-auth>=2,<3' 'boto3>=1.34,<2' 'botocore[crt]>=1.34,<2' 'requests>=2.31,<3' 'pytest>=8,<9'
	"$(VENV)/bin/ansible-galaxy" collection install -r ansible/requirements.yaml -p "$(VENV)/collections"

# config/config.json is local (gitignored); config/config.example.json is the committed template.
$(CURDIR)/config/config.json:
	@echo 'config/config.json is missing: cp config/config.example.json config/config.json, then set your GCP project and AWS account.' >&2
	@exit 1

# Offline: the resolve root has no providers and keeps its state under .deploy/.
$(RESOLVED): $(CONFIG_FILE) $(wildcard $(CURDIR)/terraform/modules/vm-config/*.tf) $(CURDIR)/terraform/resolve/main.tf
	$(CONFIG_PYTHON) scripts/validate_config.py --config "$(CONFIG_FILE)"
	mkdir -p "$(CURDIR)/.deploy"
	$(RESOLVE_TF) init -input=false >/dev/null
	$(RESOLVE_TF) apply -auto-approve -input=false -var 'config_file=$(CONFIG_FILE)' >/dev/null
	$(RESOLVE_TF) output -json ansible > "$@.tmp"
	mv "$@.tmp" "$@"

# Offline: no cloud credentials; runs on the committed example, not on your config.json.
test:
	$(CONFIG_PYTHON) -m pytest -q tests
	terraform -chdir=$(CURDIR)/terraform/modules/vm-config init -input=false >/dev/null
	terraform -chdir=$(CURDIR)/terraform/modules/vm-config test

resolve:
	rm -f "$(RESOLVED)"
	$(MAKE) --no-print-directory "$(RESOLVED)"

validate: $(RESOLVED)
	$(LOCAL_PLAYBOOK) ansible/playbooks/validate.yaml

config-validate: $(CONFIG_FILE)
	$(CONFIG_PYTHON) scripts/validate_config.py --config "$(CONFIG_FILE)"

start: $(RESOLVED)
	$(LOCAL_PLAYBOOK) ansible/playbooks/start.yaml

start-aws: $(RESOLVED)
	$(LOCAL_PLAYBOOK) ansible/playbooks/start-aws.yaml -e deployment_cloud=aws

configure: $(RESOLVED)
	$(LOCAL_PLAYBOOK) ansible/playbooks/configure.yaml

configure-aws: $(RESOLVED)
	$(PLAYBOOK) -i localhost, -e ansible_python_interpreter=$(VENV)/bin/python -e deployment_cloud=aws -e 'deployment_inventory=$(AWS_INVENTORY)' ansible/playbooks/configure-aws.yaml

build: $(RESOLVED)
	$(LOCAL_PLAYBOOK) ansible/playbooks/build.yaml -e 'build_release_file=$(RELEASE)'

build-aws: $(RESOLVED)
	$(LOCAL_PLAYBOOK) ansible/playbooks/build.yaml -e deployment_cloud=aws -e 'build_release_file=$(AWS_RELEASE)'

deploy: $(RESOLVED)
	$(LOCAL_PLAYBOOK) ansible/playbooks/release.yaml -e 'build_release_file=$(RELEASE)'
	$(PLAYBOOK) -i "$(INVENTORY)" ansible/playbooks/site.yaml -e '@$(RELEASE)'

deploy-ui: $(RESOLVED)
	$(LOCAL_PLAYBOOK) ansible/playbooks/release.yaml -e 'build_release_file=$(RELEASE)'
	$(PLAYBOOK) -i "$(INVENTORY)" ansible/playbooks/wait.yaml --limit ui
	$(PLAYBOOK) -i "$(INVENTORY)" ansible/playbooks/ui.yaml -e '@$(RELEASE)'

deploy-aws: $(RESOLVED)
	$(LOCAL_PLAYBOOK) ansible/playbooks/build.yaml -e deployment_cloud=aws -e 'build_release_file=$(AWS_RELEASE)'
	$(LOCAL_PLAYBOOK) ansible/playbooks/start-aws.yaml -e deployment_cloud=aws
	$(PLAYBOOK) -i localhost, -e ansible_python_interpreter=$(VENV)/bin/python -e deployment_cloud=aws -e 'deployment_inventory=$(AWS_INVENTORY)' ansible/playbooks/configure-aws.yaml
	$(PLAYBOOK) -i "$(AWS_INVENTORY)" ansible/playbooks/site.yaml -e deployment_cloud=aws -e '@$(AWS_RELEASE)'

k3s: $(RESOLVED)
	$(PLAYBOOK) -i "$(INVENTORY)" ansible/playbooks/wait.yaml --limit 'k3s_servers:k3s_workers'
	$(PLAYBOOK) -i "$(INVENTORY)" ansible/playbooks/k3s.yaml $(K3S_VAULT_ARGS)

deploy-k8s: $(RESOLVED)
	$(LOCAL_PLAYBOOK) ansible/playbooks/release.yaml -e 'build_release_file=$(RELEASE)' -e '{"start_groups": ["k3s_servers", "k3s_workers"]}'
	$(PLAYBOOK) -i "$(INVENTORY)" ansible/playbooks/wait.yaml --limit k3s_servers
	$(PLAYBOOK) -i "$(INVENTORY)" ansible/playbooks/k8s-app.yaml -e '@$(RELEASE)'

inventory: configure
	"$(VENV)/bin/ansible-inventory" -i "$(INVENTORY)" --graph

inventory-aws: configure-aws
	"$(VENV)/bin/ansible-inventory" -i "$(AWS_INVENTORY)" --graph

# Both dynamic sources at once; deployments still target one cloud at a time.
inventory-all: configure configure-aws
	"$(VENV)/bin/ansible-inventory" -i "$(INVENTORY)" -i "$(AWS_INVENTORY)" --graph

# One infrastructure root; cloud placement is selected for each VM in the YAML.
# Backend initialization/state migration is deliberately explicit: terraform/MIGRATION.md.
tf-init-local:
	$(TF) init -backend=false

tf-validate: config-validate
	$(TF) fmt -check -recursive
	$(TF) validate

tf-plan: config-validate
	$(TF) plan -var="config_file=$(CONFIG_FILE)" -out="$(TF_PLAN)" $(TF_ARGS)
