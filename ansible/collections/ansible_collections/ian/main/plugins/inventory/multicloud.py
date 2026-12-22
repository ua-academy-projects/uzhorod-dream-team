# -*- coding: utf-8 -*-
# SPDX-License-Identifier: GPL-2.0-or-later
"""Inventory ian.main.multicloud: runs the GCP, AWS and Azure inventory plugins for this project and routes ssh through the bastions."""

from __future__ import annotations

DOCUMENTATION = r"""
name: multicloud
author: ian
version_added: "1.0.0"
short_description: GCP, AWS and Azure VMs of this project, reached through the bastions
description:
  - Reads C(config.json) and runs the real plugin of every cloud in use (C(google.cloud.gcp_compute) / C(amazon.aws.aws_ec2) /
    C(azure.azcollection.azure_rm)), with the project / region / subscription taken from C(config.json).
  - The clouds in use are C(default_provider) plus every C(cloud) set on an instance or on the bastion and C(managed_db.cloud)
    (when enabled); the C(clouds) option overrides that.
  - Only running VMs of this project are seen (GCP label C(project=<name>), AWS and Azure tag C(project=<name>)). All are set by Terraform.
    The nodes of GKE (label C(goog-gke-node)) and of EKS (tag C(node_pool), set by Terraform) are left out.
  - "Host names are VM names (AWS: the C(Name) tag) and must be unique across clouds. Every host gets C(cloud), C(private_ip),
    C(public_ip), C(instance_id), C(zone) and the connection variables. VMs without a public IP get a C(ProxyCommand) through
    the bastion of their own cloud."
  - "Groups: C(gcp), C(aws), C(azure), and by the C(role) label / tag: C(bastions) (C(bastion)), C(k3s_control_plane)
    (C(k3s-control-plane)) and C(k3s_worker) (C(k3s-worker-node))."
  - "Host variables of the cloud plugins with a reserved name (C(name), C(tags) of Azure) are renamed C(<cloud>_<name>)
    (C(azure_tags)). The tags of AWS are C(ec2_tags) only: the deprecated C(tags) of C(amazon.aws.aws_ec2) is turned off."
  - "Azure: only the resource group C(<name>-rg) of Terraform is read. C(azure.azcollection) needs its whole Azure SDK
    (its C(requirements.txt)) in the Python of Ansible: the venv of C(ansible/README.md)."
requirements:
  - "The Python packages of the plugins in use: C(google-auth) and C(requests) (GCP), C(boto3) (AWS; C(awscrt) too for the credentials of C(aws login)), the C(requirements.txt) of
    C(azure.azcollection) (Azure). Credentials: C(gcloud auth application-default login), AWS credentials, C(az login)."
options:
  plugin:
    description: Must be C(ian.main.multicloud).
    required: true
    choices: ['ian.main.multicloud']
  clouds:
    description: Clouds to query. By default those C(config.json) uses.
    type: list
    elements: str
    default: []
  gcp:
    description: Extra options passed to C(google.cloud.gcp_compute) (override the defaults of this plugin, for example C(auth_kind)).
    type: dict
    default: {}
  aws:
    description: Extra options passed to C(amazon.aws.aws_ec2) (override the defaults of this plugin, for example C(profile)).
    type: dict
    default: {}
  azure:
    description: Extra options passed to C(azure.azcollection.azure_rm) (override the defaults of this plugin, for example C(auth_source)).
    type: dict
    default: {}
"""

import os
import sys

from ansible.errors import AnsibleError
from ansible.plugins.inventory import BaseInventoryPlugin
from ansible.plugins.loader import inventory_loader
from ansible.vars.reserved import is_reserved_name
from ansible.utils.display import Display

from ansible_collections.ian.main.plugins.plugin_utils.osm import OsmError, load_config

try:  # ansible-core >= 2.19 renders only strings marked as trusted templates
    from ansible.template import trust_as_template
except ImportError:
    def trust_as_template(value):
        return value

display = Display()

BASES = {"gcp": "google.cloud.gcp_compute", "aws": "amazon.aws.aws_ec2", "azure": "azure.azcollection.azure_rm"}
# the hop to the bastion goes over the internet: remember its host key
BASTION_SSH = "-o StrictHostKeyChecking=accept-new"
# private addresses are reused when a VM is recreated
PRIVATE_SSH = "-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"


def _q(text):
    """A Python string as a Jinja string literal."""
    return "'" + str(text).replace("\\", "\\\\").replace("'", "\\'") + "'"


class InventoryModule(BaseInventoryPlugin):
    NAME = "ian.main.multicloud"

    def verify_file(self, path):
        return super().verify_file(path) and path.endswith(("multicloud.yml", "multicloud.yaml"))

    # ---- which clouds -------------------------------------------------------------------------------------

    @staticmethod
    def _clouds(cfg, override):
        if override:
            clouds = list(override)
        else:
            default = cfg["default_provider"]
            vms = list(cfg.get("instances", {}).values()) + [cfg.get("bastion", {})]
            # the managed database in another cloud brings the bastion of that cloud (main.tf)
            db = cfg.get("managed_db", {})
            db_clouds = [db.get("cloud", default)] if db.get("enabled") else []
            clouds = list(dict.fromkeys([default] + [vm.get("cloud", default) for vm in vms] + db_clouds))
        unknown = [c for c in clouds if c not in BASES or c not in cfg["providers"]]
        if unknown:
            raise AnsibleError(f"unsupported clouds: {', '.join(unknown)}")
        return clouds

    # ---- what each cloud's plugin is told -----------------------------------------------------------------

    def _gcp_options(self, cfg, user, key):
        p = cfg["providers"]["gcp"]
        public_ip = "(networkInterfaces[0].accessConfigs | default([{}]) | first).natIP | default('')"
        compose = {
            "private_ip": "networkInterfaces[0].networkIP",
            "public_ip": public_ip,
            "instance_id": "name",
            "zone": "zone | regex_replace('.*/', '')",
            "ansible_host": f"({public_ip}) or networkInterfaces[0].networkIP",
        }
        options = {
            "projects": [p["project_id"]],
            "zones": list(p["zones"].values()),
            "auth_kind": "application",
            # nodes of GKE are not ours to configure; they get the labels of the cluster, `project` too if it has it
            "filters": ["status = RUNNING", f"labels.project = {cfg['name']}", "NOT labels.goog-gke-node:*"],
            "hostnames": ["name"],
        }
        return self._with_common(options, "gcp", compose, "(labels | default({}))", user, key)

    def _aws_options(self, cfg, user, key):
        p = cfg["providers"]["aws"]
        compose = {
            "private_ip": "private_ip_address",
            "public_ip": "public_ip_address | default('')",
            "instance_id": "instance_id",
            "zone": "placement.availability_zone",
            "ansible_host": "public_ip_address | default('') or private_ip_address",
        }
        options = {
            "regions": [p["region"]],
            "filters": {"instance-state-name": "running", "tag:project": cfg["name"]},
            # nodes of EKS are not ours to configure (modules/kubernetes/aws tags them node_pool)
            "exclude_filters": [{"tag-key": "node_pool"}],
            "hostnames": ["tag:Name"],
            # only ec2_tags: the host variable tags is deprecated (a warning on every run) and a reserved name
            "use_deprecated_tags": False,
        }
        return self._with_common(options, "aws", compose, "(ec2_tags | default({}))", user, key)

    def _azure_options(self, cfg, user, key):
        p = cfg["providers"]["azure"]
        public_ip = "public_ipv4_address | default([], true) | first | default('')"
        compose = {
            "private_ip": "private_ipv4_addresses | first",
            "public_ip": public_ip,
            "instance_id": "name",
            "zone": "availability_zone | default([], true) | first | default('')",
            "ansible_host": f"({public_ip}) or (private_ipv4_addresses | first)",
        }
        options = {
            "subscription_id": p["subscription_id"],
            "auth_source": "auto",  # environment, ~/.azure/credentials or az login
            # the resource group of Terraform (modules/network/azure), not every group of the subscription
            "include_vm_resource_groups": [f"{cfg['name']}-rg"],
            "plain_host_names": True,  # without it every name gets a hash suffix
            # stopped and unfinished VMs are left out by default_host_filters of the plugin
            "exclude_host_filters": [f"(tags | default({{}}, true)).get('project') != {_q(cfg['name'])}"],
        }
        options = self._with_common(options, "azure", compose, "(tags | default({}, true))", user, key)
        # the same two settings under the names of azure_rm
        options["conditional_groups"] = options.pop("groups")
        options["fail_on_template_errors"] = options.pop("strict")
        return options

    @staticmethod
    def _with_common(options, cloud, compose, labels, user, key):
        """What is the same in every cloud: connection variables and groups."""
        compose = dict(compose, cloud=_q(cloud), ansible_user=_q(user))
        if key:
            compose["ansible_ssh_private_key_file"] = _q(key)
        role = f"{labels}.role | default('')"
        groups = {
            cloud: "true",
            "bastions": f"{role} == 'bastion'",
            "k3s_control_plane": f"{role} == 'k3s-control-plane'",
            "k3s_worker": f"{role} == 'k3s-worker-node'",
        }
        return dict(
            options,
            strict=True,
            compose={k: trust_as_template(v) for k, v in compose.items()},
            groups={k: trust_as_template(v) for k, v in groups.items()},
        )

    # ---- plumbing -----------------------------------------------------------------------------------------

    @staticmethod
    def _check_azure_sdk():
        """azure.azcollection imports its whole SDK in one block: one missing package and it fails later with
        `name 'AzureCliCredential' is not defined`. Say which package is missing instead."""
        try:
            from ansible_collections.azure.azcollection.plugins.module_utils import azure_rm_common
        except ImportError as exc:
            raise AnsibleError(f"azure.azcollection is not installed: ansible-galaxy collection install -r requirements.yml -p collections ({exc})") from exc
        error = getattr(azure_rm_common, "AZURE_IMPORT_ERROR", None)
        if error:
            missing = error.strip().splitlines()[-1]
            raise AnsibleError(
                f"azure.azcollection cannot import the Azure SDK in {sys.executable}: {missing}. "
                "Install it into the Python of Ansible (the venv of ansible/README.md): "
                "pip install -r collections/ansible_collections/azure/azcollection/requirements.txt"
            )

    def _run_base(self, cloud, options, inventory, loader, path):
        if cloud == "azure":
            self._check_azure_sdk()
        base = inventory_loader.get(BASES[cloud])
        if base is None:
            raise AnsibleError(f"inventory plugin {BASES[cloud]} not found: ansible-galaxy collection install {BASES[cloud].rsplit('.', 1)[0]}")
        options = dict(options, plugin=base.NAME)

        # the file on disk is ours, not the base plugin's: hand it the options built above instead of letting it read the file
        def read(_path):
            base.set_options(direct=options, var_options=base._vars)
            return options

        base._read_config_data = read
        display.vv(f"multicloud: {cloud} via {BASES[cloud]}")
        base.parse(inventory, loader, path, cache=False)

    @staticmethod
    def _rename_reserved(inventory, cloud):
        """The cloud plugins set `name` and `tags`, names of play keywords: ansible warns on every run. Keep them as <cloud>_<name>."""
        for host in inventory.hosts.values():
            if host.vars.get("cloud") != cloud:
                continue
            for key in [k for k in host.vars if is_reserved_name(k)]:
                inventory.set_variable(host.name, f"{cloud}_{key}", host.vars[key])
                del host.vars[key]

    @staticmethod
    def _through_bastions(inventory, user, key):
        """Hosts without a public IP are reached through the bastion of their own cloud."""
        group = inventory.groups.get("bastions")
        addresses = {h.vars.get("cloud"): h.vars.get("public_ip") for h in (group.get_hosts() if group else [])}
        identity = f"-i {key} " if key else ""
        unreachable = set()
        for name, host in list(inventory.hosts.items()):
            cloud = host.vars.get("cloud")
            if cloud not in BASES or host.vars.get("public_ip"):
                continue
            address = addresses.get(cloud)
            if not address:
                unreachable.add(cloud)
                continue
            args = f'-o ProxyCommand="ssh -W %h:%p {identity}{BASTION_SSH} {user}@{address}" {PRIVATE_SSH}'
            inventory.set_variable(name, "ansible_ssh_common_args", args)
        for cloud in sorted(unreachable):
            display.warning(f"multicloud: no running {cloud} bastion with a public IP; private {cloud} VMs are unreachable")

    def parse(self, inventory, loader, path, cache=True):
        super().parse(inventory, loader, path, cache)
        own = self._read_config_data(path)

        try:
            cfg = load_config()
        except OsmError as exc:
            raise AnsibleError(str(exc)) from exc

        user = cfg["ssh"]["user"]
        pub = os.path.expanduser(cfg["ssh"].get("public_key", ""))
        key = pub[:-4] if pub.endswith(".pub") else ""

        builders = {"gcp": self._gcp_options, "aws": self._aws_options, "azure": self._azure_options}
        seen = {}
        for cloud in self._clouds(cfg, own.get("clouds")):
            options = builders[cloud](cfg, user, key)
            options.update(own.get(cloud) or {})
            self._run_base(cloud, options, inventory, loader, path)
            self._rename_reserved(inventory, cloud)

            # a VM with the same name in a second cloud would silently overwrite the first one
            clash = [n for n, c in seen.items() if inventory.hosts[n].vars.get("cloud") != c]
            if clash:
                raise AnsibleError(f"the same VM name in two clouds: {', '.join(sorted(clash))}")
            seen = {n: h.vars.get("cloud") for n, h in inventory.hosts.items()}

        self._through_bastions(inventory, user, key)
