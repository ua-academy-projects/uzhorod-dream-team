# -*- coding: utf-8 -*-
"""Inventory plugin: the VMs of CityBikes in Azure."""

DOCUMENTATION = r"""
name: azure
short_description: The VMs of CityBikes in Azure
description:
  - The VMs that config.json puts in Azure (a VM's C(cloud), else C(default_cloud)), and the bastion of Azure,
    when they exist there (the tag C(vm) of the VMs in the resource group C(<prefix>)).
  - Their private IPs come from config.json (the subnet + ip_index), the bastion's public IP from Azure.
  - The same groups, settings (C(citybikes_vm)) and connection as citybikes.infra.gcp.
  - The service principal of infra/bootstrap (ARM_* in terraform.env). Nothing is asked of Azure while
    config.json puts nothing there.
  - The name of the inventory file must end with C(azure.yml).
options:
  plugin:
    description: Marks the file as ours.
    required: true
    choices: [citybikes.infra.azure]
  config:
    description: Path of config.json. Default C(../../infra/config.json) from the inventory file.
    type: path
    env:
      - name: CITYBIKES_CONFIG
requirements: [requests]
"""

EXAMPLES = r"""
# ansible/inventory/azure.yml
plugin: citybikes.infra.azure
"""

import ipaddress
import os

from ansible.errors import AnsibleParserError
from ansible.plugins.inventory import BaseInventoryPlugin

from ansible_collections.citybikes.infra.plugins.inventory.gcp import (
    clouds_in_use, connection, expected_vms, groups_of, read_json, vm_settings)
from ansible_collections.citybikes.infra.plugins.module_utils import azure

CLOUD = "azure"


class InventoryModule(BaseInventoryPlugin):
    NAME = "citybikes.infra.azure"

    def verify_file(self, path):
        return super().verify_file(path) and path.endswith(("azure.yml", "azure.yaml"))

    def parse(self, inventory, loader, path, cache=True):
        super().parse(inventory, loader, path, cache)
        self._read_config_data(path)
        config_file = os.path.abspath(
            self.get_option("config") or os.path.join(os.path.dirname(path), "..", "..", "infra", "config.json")
        )
        config = read_json(config_file)
        expected = self.inventory.groups["all"].get_vars().get("citybikes_vms_expected", [])
        self.inventory.set_variable("all", "citybikes_config_file", config_file)
        self.inventory.set_variable("all", "citybikes_vms_expected", sorted(set(expected) | set(expected_vms(config, CLOUD))))
        if CLOUD not in clouds_in_use(config):
            return

        prefix = config["prefix"]
        arm = azure.session(azure.ARM)
        group = azure.resource_group(prefix)
        found = arm.get(group + "/providers/Microsoft.Compute/virtualMachines?api-version=2024-07-01", timeout=30)
        if found.status_code == 404:
            return
        if not found.ok:
            raise AnsibleParserError("Azure, the VMs of %s: %s" % (prefix, azure.error_of(found)))
        existing = {vm["tags"]["vm"] for vm in found.json()["value"] if "vm" in vm.get("tags", {})}
        address = arm.get(group + "/providers/Microsoft.Network/publicIPAddresses/%s-bastion?api-version=2024-05-01" % prefix, timeout=30)
        bastion_ip = address.json()["properties"].get("ipAddress") if address.ok else None

        known_hosts = os.path.join(os.path.dirname(os.path.dirname(config_file)), ".ssh_known_hosts")
        network = config["clouds"][CLOUD]["network"]
        ours = [name for name in config["vms"]["instances"] if vm_settings(config, name, CLOUD)["cloud"] == CLOUD]
        for name in ours + ["bastion"]:
            if name not in existing:
                continue
            vm = vm_settings(config, name, CLOUD)
            host = "%s-bastion-azure" % prefix if vm["bastion"] else "%s-%s" % (prefix, name)
            subnet = network["public_subnet"] if vm["bastion"] else network["subnet_cidr"]
            private_ip = str(ipaddress.ip_network(subnet)[vm["ip_index"]])

            self.inventory.add_host(host)
            self.inventory.set_variable(host, "vm", name)
            self.inventory.set_variable(host, "private_ip", private_ip)
            self.inventory.set_variable(host, "public_ip", bastion_ip if vm["bastion"] else "")
            self.inventory.set_variable(host, "citybikes_vm", vm)
            for group_name in groups_of(config, name, vm):
                self.inventory.add_group(group_name)
                self.inventory.add_child(group_name, host)
            if bastion_ip:
                settings = connection(config["ssh"], vm, private_ip, bastion_ip, known_hosts, prefix + "-bastion")
                for key, value in settings.items():
                    self.inventory.set_variable(host, key, value)