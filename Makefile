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
AWS_INVENTORY ?= $(CURDIR)/.deploy/inventory.aws.yaml
LOCAL_PLAYBOOK = $(PLAYBOOK) -i localhost, -e ansible_python_interpreter=$(VENV)/bin/python -e 'deployment_inventory=$(INVENTORY)'
# Documentation-only commits don't create a new application release.
RELEASE ?= $(CURDIR)/.deploy/releases/$(shell git log -1 --format=%H -- DataFetcher ':(exclude)DataFetcher/**/*.md' ':(exclude)DataFetcher/*.md').json
AWS_RELEASE ?= $(CURDIR)/.deploy/releases/$(shell git log -1 --format=%H -- DataFetcher ':(exclude)DataFetcher/**/*.md' ':(exclude)DataFetcher/*.md')-aws.json
TF := terraform -chdir=$(CURDIR)/terraform
CONFIG_FILE ?= $(CURDIR)/config/config.json
TF_ARGS ?=
TF_PLAN ?= /tmp/datamonitor.tfplan

.PHONY: help setup validate config-validate configure configure-aws start start-aws build build-aws deploy deploy-ui deploy-aws inventory inventory-aws tf-init-local tf-validate tf-plan

help:
	@echo 'make tf-init-local — initialize the combined AWS/GCP Terraform without backend access'
	@echo 'make tf-validate   — format/schema checks for the combined AWS/GCP Terraform'
	@echo 'make config-validate — validate config.json against its JSON Schema'
	@echo 'make tf-plan       — validate config, then save a combined plan; TF_ARGS accepts variable flags'
	@echo 'make setup      — install local Ansible dependencies once'
	@echo 'make deploy     — build/reuse the release, start VMs, deploy all services'
	@echo 'make deploy-ui  — build/reuse the release, start VMs, update UI only'
	@echo 'make deploy-aws — build/reuse AWS images, start configured AWS VMs and deploy through SSM'
	@echo 'make validate   — check app/infrastructure and monitoring configuration locally'
	@echo 'make configure  — validate config and generate the dynamic inventory source'
	@echo 'make configure-aws — validate config and generate AWS EC2/SSM inventory'
	@echo 'make start      — start existing stopped VMs'
	@echo 'make build      — build/reuse the application release'
	@echo 'make inventory  — list running GCP hosts'
	@echo 'make inventory-aws — list running AWS hosts discovered through EC2 inventory'
	@echo 'make deploy RELEASE=/absolute/path/release.json — deploy an existing release'

setup:
	python3 -m venv "$(VENV)"
	"$(VENV)/bin/python" -m pip install 'ansible-core>=2.20,<2.21' 'jsonschema>=4.18,<5' 'google-auth>=2,<3' 'boto3>=1.34,<2' 'requests>=2.31,<3'
	"$(VENV)/bin/ansible-galaxy" collection install -r ansible/requirements.yaml -p "$(VENV)/collections"

validate:
	$(LOCAL_PLAYBOOK) ansible/playbooks/validate.yaml

config-validate:
	$(CONFIG_PYTHON) scripts/validate_config.py --config "$(CONFIG_FILE)"

start:
	$(LOCAL_PLAYBOOK) ansible/playbooks/start.yaml

start-aws:
	$(LOCAL_PLAYBOOK) ansible/playbooks/start-aws.yaml -e deployment_cloud=aws

configure:
	$(LOCAL_PLAYBOOK) ansible/playbooks/configure.yaml

configure-aws:
	$(PLAYBOOK) -i localhost, -e ansible_python_interpreter=$(VENV)/bin/python -e 'deployment_inventory=$(AWS_INVENTORY)' ansible/playbooks/configure-aws.yaml

build:
	$(LOCAL_PLAYBOOK) ansible/playbooks/build.yaml -e 'build_release_file=$(RELEASE)'

build-aws:
	$(LOCAL_PLAYBOOK) ansible/playbooks/build.yaml -e deployment_cloud=aws -e 'build_release_file=$(AWS_RELEASE)'

deploy:
	$(LOCAL_PLAYBOOK) ansible/playbooks/release.yaml -e 'build_release_file=$(RELEASE)'
	$(PLAYBOOK) -i "$(INVENTORY)" ansible/playbooks/site.yaml -e '@$(RELEASE)'

deploy-ui:
	$(LOCAL_PLAYBOOK) ansible/playbooks/release.yaml -e 'build_release_file=$(RELEASE)'
	$(PLAYBOOK) -i "$(INVENTORY)" ansible/playbooks/wait.yaml --limit ui
	$(PLAYBOOK) -i "$(INVENTORY)" ansible/playbooks/ui.yaml -e '@$(RELEASE)'

deploy-aws:
	$(LOCAL_PLAYBOOK) ansible/playbooks/build.yaml -e deployment_cloud=aws -e 'build_release_file=$(AWS_RELEASE)'
	$(LOCAL_PLAYBOOK) ansible/playbooks/start-aws.yaml -e deployment_cloud=aws
	$(PLAYBOOK) -i localhost, -e ansible_python_interpreter=$(VENV)/bin/python -e 'deployment_inventory=$(AWS_INVENTORY)' ansible/playbooks/configure-aws.yaml
	$(PLAYBOOK) -i "$(AWS_INVENTORY)" ansible/playbooks/site.yaml -e deployment_cloud=aws -e '@$(AWS_RELEASE)'

inventory: configure
	"$(VENV)/bin/ansible-inventory" -i "$(INVENTORY)" --graph

inventory-aws: configure-aws
	"$(VENV)/bin/ansible-inventory" -i "$(AWS_INVENTORY)" --graph

# One infrastructure root; cloud placement is selected for each VM in the YAML.
# Backend initialization/state migration is deliberately explicit: terraform/MIGRATION.md.
tf-init-local:
	$(TF) init -backend=false

tf-validate: config-validate
	$(TF) fmt -check -recursive
	$(TF) validate

tf-plan: config-validate
	$(TF) plan -var="config_file=$(CONFIG_FILE)" -out="$(TF_PLAN)" $(TF_ARGS)
