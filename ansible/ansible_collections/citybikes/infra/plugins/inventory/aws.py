# -*- coding: utf-8 -*-
"""Inventory plugin: the VMs of CityBikes in AWS."""

DOCUMENTATION = r"""
name: aws
short_description: The VMs of CityBikes in AWS
description:
  - The VMs that config.json puts in AWS (a VM's C(cloud), else C(default_cloud)), and the bastion of AWS,
    when they exist there (the tag C(vm) of the instances with the tag C(app) = prefix).
  - Their private IPs come from config.json (the subnet + ip_index), the bastion's public IP from AWS.
  - The same groups, settings (C(citybikes_vm)) and connection as citybikes.infra.gcp.
  - The profile of infra/bootstrap (AWS_PROFILE in terraform.env). Nothing is asked of AWS while
    config.json puts nothing there.
  - The name of the inventory file must end with C(aws.yml).
options:
  plugin:
    description: Marks the file as ours.
    required: true
    choices: [citybikes.infra.aws]
  config:
    description: Path of config.json. Default C(../../infra/config.json) from the inventory file.
    type: path
    env:
      - name: CITYBIKES_CONFIG
requirements: [boto3]
"""

EXAMPLES = r"""
# ansible/inventory/aws.yml
plugin: citybikes.infra.aws
"""

import ipaddress
import os

from ansible.plugins.inventory import BaseInventoryPlugin

from ansible_collections.citybikes.infra.plugins.inventory.gcp import (
    clouds_in_use, connection, expected_vms, groups_of, read_json, vm_settings)
from ansible_collections.citybikes.infra.plugins.module_utils import aws

CLOUD = "aws"


class InventoryModule(BaseInventoryPlugin):
    NAME = "citybikes.infra.aws"

    def verify_file(self, path):
        return super().verify_file(path) and path.endswith(("aws.yml", "aws.yaml"))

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
        ec2 = aws.session(aws.region_of(config)).client("ec2")
        pages = ec2.get_paginator("describe_instances").paginate(Filters=[
            {"Name": "tag:app", "Values": [prefix]},
            {"Name": "instance-state-name", "Values": ["pending", "running", "stopping", "stopped"]},
        ])
        instances = {
            tags["vm"]: instance
            for page in pages for reservation in page["Reservations"] for instance in reservation["Instances"]
            for tags in [{tag["Key"]: tag["Value"] for tag in instance.get("Tags", [])}] if "vm" in tags
        }
        bastion_ip = instances.get("bastion", {}).get("PublicIpAddress")

        known_hosts = os.path.join(os.path.dirname(os.path.dirname(config_file)), ".ssh_known_hosts")
        network = config["clouds"][CLOUD]["network"]
        ours = [name for name in config["vms"]["instances"] if vm_settings(config, name, CLOUD)["cloud"] == CLOUD]
        for name in ours + ["bastion"]:
            if name not in instances:
                continue
            vm = vm_settings(config, name, CLOUD)
            host = "%s-bastion-aws" % prefix if vm["bastion"] else "%s-%s" % (prefix, name)
            subnet = network["public_subnet"] if vm["bastion"] else network["subnet_cidr"]
            private_ip = str(ipaddress.ip_network(subnet)[vm["ip_index"]])

            self.inventory.add_host(host)
            self.inventory.set_variable(host, "vm", name)
            self.inventory.set_variable(host, "private_ip", private_ip)
            self.inventory.set_variable(host, "public_ip", bastion_ip if vm["bastion"] else "")
            self.inventory.set_variable(host, "citybikes_vm", vm)
            for group_name in groups_of(vm):
                self.inventory.add_group(group_name)
                self.inventory.add_child(group_name, host)
            if bastion_ip:
                settings = connection(config["ssh"], vm, private_ip, bastion_ip, known_hosts, prefix + "-bastion")
                for key, value in settings.items():
                    self.inventory.set_variable(host, key, value)
