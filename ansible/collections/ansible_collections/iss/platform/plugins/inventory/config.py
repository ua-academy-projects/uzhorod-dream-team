from __future__ import annotations

DOCUMENTATION = r"""
name: config
short_description: VMs and bastions of every cloud, read from the project config.json
description:
  - Builds the inventory from config.json without any network call, so the same run covers VMs in GCP, AWS and Azure.
  - Every host is reached directly at its private IP, which the controller reaches through the Tailscale subnet routers.
  - Hosts are C(<name_prefix>-<key>) for every VM in C(vms) and C(<name_prefix>-<cloud>-jump) for every cloud that has VMs and a C(clouds.<cloud>.bastion).
  - Groups are the VM key, C(k3s) (servers), C(k3s_agent), C(bastion) and the cloud name.
  - Group C(k8s_api) holds the host that talks to the Kubernetes API, with C(iss_k8s_flavor), C(iss_k8s_kubeconfig), C(iss_kubectl) and C(iss_k8s_become); for k3s the first server in key order, for a managed cluster (C(kubernetes.type) C(managed)) a local host C(<name_prefix>-gke), C(<name_prefix>-aks) or C(<name_prefix>-eks).
  - O(ssh_private_key_file) and O(known_hosts) go into SSH arguments and must not contain spaces, quotes or shell characters.
  - The inventory file name must end with C(config.yml) or C(config.yaml).
version_added: 2.0.0
author:
  - ISS position tracker (@iss-position-tracker)
options:
  plugin:
    description: Marks this file as an inventory of this plugin.
    type: str
    required: true
    choices: [iss.platform.config]
  config_file:
    description: Path of config.json; defaults to C(config.json) two directories above the inventory file (the project root for C(ansible/inventory/iss.config.yml)).
    type: path
    env:
      - name: ISS_CONFIG
  admin_user:
    description: SSH user on every host.
    type: str
    default: iss-admin
  ssh_private_key_file:
    description: SSH private key for every host; defaults to C(access.ssh_public_key) without C(.pub).
    type: path
  known_hosts:
    description: known_hosts file for every host; defaults to C(~/.ssh/iss_gcp/<name_prefix>_known_hosts).
    type: path
"""

EXAMPLES = r"""
plugin: iss.platform.config
admin_user: iss-admin
"""

import json
import os
import shlex
import sys

from ansible.errors import AnsibleParserError
from ansible.plugins.inventory import BaseInventoryPlugin

CLOUDS = ("gcp", "aws", "azure")


def check_plain(name, value):
    if not value or shlex.quote(value) != value:
        raise AnsibleParserError("%s must not be empty or contain spaces, quotes or shell characters: %r" % (name, value))


def location(config, cloud):
    entry = config.get("clouds", {}).get(cloud, {})
    place = dict(config["project"], **entry.get("place", {}))
    region = entry.get("region", {}).get(place.get("region"), {})
    return region.get("name", ""), region.get("zones", {}).get(place.get("zone"), "")


def build_hosts(config, options):
    prefix = config["project"]["name_prefix"]
    key_file = options["ssh_private_key_file"]
    if not key_file:
        key_file = config["access"]["ssh_public_key"]
        key_file = key_file[:-4] if key_file.endswith(".pub") else key_file
    key_file = os.path.expanduser(key_file)
    known_hosts = os.path.expanduser(options["known_hosts"] or "~/.ssh/iss_gcp/%s_known_hosts" % prefix)
    check_plain("ssh_private_key_file", key_file)
    check_plain("known_hosts", known_hosts)
    ssh_args = "-o UserKnownHostsFile=%s -o StrictHostKeyChecking=accept-new -o IdentitiesOnly=yes" % known_hosts
    default = config.get("provider", "gcp")
    ssh_port = int(config["access"].get("ssh_port", 22))

    def host(ip, cloud, key, port, groups, extra=None):
        region, zone = location(config, cloud)
        values = {
            "ansible_host": ip,
            "iss_internal_ip": ip,
            "iss_cloud": cloud,
            "iss_key": key,
            "iss_region": region,
            "iss_zone": zone,
            "ansible_user": options["admin_user"],
            "ansible_port": port,
            "ansible_ssh_private_key_file": key_file,
            "ansible_ssh_common_args": ssh_args,
        }
        values.update(extra or {})
        return {"groups": groups + [cloud], "vars": values}

    hosts = {}
    used = set()
    for key in sorted(config.get("vms", {})):
        vm = config["vms"][key]
        cloud = vm.get("cloud", default)
        if cloud not in CLOUDS:
            raise AnsibleParserError("vms.%s.cloud %r is not one of %s" % (key, cloud, ", ".join(CLOUDS)))
        used.add(cloud)
        role = vm.get("role", "server")
        hosts["%s-%s" % (prefix, key)] = host(vm["ip"], cloud, key, 22, [key, "k3s" if role == "server" else "k3s_agent"])
    k8s = config.get("kubernetes", {"type": "k3s"})
    if k8s.get("type") == "managed":
        cloud = k8s["cloud"]
        flavor = {"gcp": "gke", "azure": "aks", "aws": "eks"}[cloud]
        name = "%s-%s" % (prefix, flavor)
        kubeconfig = os.path.expanduser("~/.kube/%s.yaml" % name)
        region, zone = location(config, cloud)
        hosts[name] = {"groups": ["k8s_api", cloud], "vars": {
            "ansible_connection": "local",
            "ansible_python_interpreter": sys.executable,
            "iss_cloud": cloud,
            "iss_region": region,
            "iss_zone": zone,
            "iss_k8s_flavor": flavor,
            "iss_k8s_name": name,
            "iss_k8s_kubeconfig": kubeconfig,
            "iss_kubectl": ["kubectl", "--kubeconfig", kubeconfig],
            "iss_k8s_become": False,
        }}
    else:
        servers = [k for k in sorted(config.get("vms", {})) if config["vms"][k].get("role", "server") == "server"]
        if servers:
            first = hosts["%s-%s" % (prefix, servers[0])]
            first["groups"].insert(0, "k8s_api")
            first["vars"].update({
                "iss_k8s_flavor": "k3s",
                "iss_k8s_kubeconfig": "/etc/rancher/k3s/k3s.yaml",
                "iss_kubectl": ["/usr/local/bin/k3s", "kubectl"],
                "iss_k8s_become": True,
            })
    for cloud in sorted(config.get("clouds", {})):
        bastion = config["clouds"][cloud].get("bastion")
        if cloud not in CLOUDS or not bastion:
            continue
        hosts["%s-%s-jump" % (prefix, cloud)] = host(
            bastion["ip"], cloud, "jump", ssh_port, ["bastion"],
            {"iss_bastion_ssh": bool(bastion.get("ssh", False))},
        )
    return hosts


class InventoryModule(BaseInventoryPlugin):
    NAME = "iss.platform.config"

    def verify_file(self, path):
        return super().verify_file(path) and path.endswith(("config.yml", "config.yaml"))

    def parse(self, inventory, loader, path, cache=False):
        super().parse(inventory, loader, path, cache)
        self._read_config_data(path)
        options = {name: self.get_option(name) for name in ("config_file", "admin_user", "ssh_private_key_file", "known_hosts")}
        if not options["config_file"]:
            options["config_file"] = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(path)), "..", "..", "config.json"))
        try:
            with open(options["config_file"]) as handle:
                config = json.load(handle)
        except (OSError, ValueError) as e:
            raise AnsibleParserError("cannot read %s: %s" % (options["config_file"], e))
        try:
            hosts = build_hosts(config, options)
        except KeyError as e:
            raise AnsibleParserError("config.json is missing %s" % e)
        for name, host in hosts.items():
            self.inventory.add_host(name)
            for group in host["groups"]:
                self.inventory.add_group(group)
                self.inventory.add_child(group, name)
            for key, value in host["vars"].items():
                self.inventory.set_variable(name, key, value)
