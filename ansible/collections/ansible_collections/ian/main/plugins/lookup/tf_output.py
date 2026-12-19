# -*- coding: utf-8 -*-
# SPDX-License-Identifier: GPL-2.0-or-later
"""Lookup plugin ian.main.tf_output: reads outputs of the Terraform root module."""

from __future__ import annotations

DOCUMENTATION = r"""
name: tf_output
author: ian
version_added: "1.0.0"
short_description: Reads an output of the Terraform root module (C(terraform output -json))
description:
  - Addresses and secrets that only exist after C(apply) come from here (the load balancer address, the managed DB and its password).
  - Runs C(terraform -chdir=<directory of config.json> output -json <name>) once per name and caches the result for the run.
  - The binary is C(terraform), or C($OSM_TERRAFORM).
options:
  _terms:
    description: Output names, for example C(api_address) or C(managed_db_password).
    required: true
    type: list
    elements: str
  default:
    description: Value returned when the output is null or missing. Without it, that is an error.
    type: raw
  dir:
    description: Root module to read, relative to the directory of config.json. Default that directory.
    type: str
"""

EXAMPLES = r"""
- name: Address of the load balancer
  ansible.builtin.debug:
    msg: "{{ lookup('ian.main.tf_output', 'api_address') }}"

- name: Managed DB password (null when the database is not created)
  ansible.builtin.debug:
    msg: "{{ lookup('ian.main.tf_output', 'managed_db_password', default='') }}"
  no_log: true
"""

RETURN = r"""
_raw:
  description: The output values, one per name.
  type: list
  elements: raw
"""

from ansible.errors import AnsibleLookupError
from ansible.plugins.lookup import LookupBase

from ansible_collections.ian.main.plugins.plugin_utils.osm import OsmError, tf_output


class LookupModule(LookupBase):
    def run(self, terms, variables=None, **kwargs):
        self.set_options(var_options=variables, direct=kwargs)
        default = self.get_option("default")

        result = []
        for name in terms:
            try:
                value = tf_output(name, self.get_option("dir"))
            except OsmError as exc:
                raise AnsibleLookupError(str(exc)) from exc
            if value is None:
                if default is None:
                    raise AnsibleLookupError(f"output '{name}' is null or not in the state (resource not created yet, or terraform apply not run?)")
                value = default
            result.append(value)
        return result
