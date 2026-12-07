# -*- coding: utf-8 -*-
# SPDX-License-Identifier: GPL-2.0-or-later
"""Inventory ian.main.multicloud: runs the GCP and AWS inventory plugins for this project and routes ssh through the bastions."""

from __future__ import annotations

DOCUMENTATION = r"""
name: multicloud
author: ian
version_added: "1.0.0"
short_description: GCP and AWS VMs of this project, reached through the bastions
description:
  - Reads C(config.json) and runs the real plugin of every cloud in use (C(google.cloud.gcp_compute) / C(amazon.aws.aws_ec2)),
    with the project / region taken from C(config.json).
  - The clouds in use are C(default_provider) plus every C(cloud) set on an instance or on the bastion; the C(clouds) option overrides that.
  - Only running VMs of this project are seen (GCP label C(project=<name>), AWS tag C(project=<name>)). Both are set by Terraform.
  - "Host names are VM names (AWS: the C(Name) tag) and must be unique across clouds. Every host gets C(cloud), C(private_ip),
    C(public_ip), C(instance_id), C(zone) and the connection variables. VMs without a public IP get a C(ProxyCommand) through
    the bastion of their own cloud."
  - "Groups: C(gcp), C(aws), and by the C(role) label / tag: C(bastions) (C(bastion)), C(k3s_control_plane)
    (C(k3s-control-plane)) and C(k3s_worker) (C(k3s-worker-node))."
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
"""

import os

from ansible.errors import AnsibleError
from ansible.plugins.inventory import BaseInventoryPlugin
from ansible.plugins.loader import inventory_loader
from ansible.utils.display import Display

from ansible_collections.ian.main.plugins.plugin_utils.osm import OsmError, load_config

try:  # ansible-core >= 2.19 renders only strings marked as trusted templates
    from ansible.template import trust_as_template
except ImportError:
    def trust_as_template(value):
        return value

display = Display()

BASES = {"gcp": "google.cloud.gcp_compute", "aws": "amazon.aws.aws_ec2"}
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
            clouds = list(dict.fromkeys([default] + [vm.get("cloud", default) for vm in vms]))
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
            "filters": ["status = RUNNING", f"labels.project = {cfg['name']}"],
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
            "hostnames": ["tag:Name"],
        }
        return self._with_common(options, "aws", compose, "(tags | default({}))", user, key)

    @staticmethod
    def _with_common(options, cloud, compose, labels, user, key):
        """What is the same in both clouds: connection variables and groups."""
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

    def _run_base(self, cloud, options, inventory, loader, path):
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

        builders = {"gcp": self._gcp_options, "aws": self._aws_options}
        seen = {}
        for cloud in self._clouds(cfg, own.get("clouds")):
            options = builders[cloud](cfg, user, key)
            options.update(own.get(cloud) or {})
            self._run_base(cloud, options, inventory, loader, path)

            # a VM with the same name in a second cloud would silently overwrite the first one
            clash = [n for n, c in seen.items() if inventory.hosts[n].vars.get("cloud") != c]
            if clash:
                raise AnsibleError(f"the same VM name in two clouds: {', '.join(sorted(clash))}")
            seen = {n: h.vars.get("cloud") for n, h in inventory.hosts.items()}

        self._through_bastions(inventory, user, key)
