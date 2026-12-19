# -*- coding: utf-8 -*-
# SPDX-License-Identifier: GPL-2.0-or-later
"""Lookup plugin ian.main.osm_config: reads values from config.json by dotted key."""

from __future__ import annotations

DOCUMENTATION = r"""
name: osm_config
author: ian
version_added: "1.0.0"
short_description: Reads a value from config.json by a dot-separated path
description:
  - The single point through which roles access C(config.json) (infrastructure and k3s settings; never IP addresses, those come from the inventory or from tf_output).
  - The key consists of dot-separated segments. A numeric segment indexes into a list.
  - If the key is missing and C(default) is not set, fails with a clear message about which part of the path was not found.
options:
  _terms:
    description: One or more keys, for example C(load_balancer.internal.ports.0).
    required: true
    type: list
    elements: str
  path:
    description:
      - Path to config.json.
      - By default, C(../config.json) relative to the directory containing ansible.cfg.
    type: path
    env:
      - name: OSM_CONFIG
  default:
    description: Value returned if the key is missing. Without it, a missing key is an error.
    type: raw
"""

EXAMPLES = r"""
- name: Single key
  ansible.builtin.debug:
    msg: "{{ lookup('ian.main.osm_config', 'kubernetes.k3s.version') }}"

- name: Whole section (dictionary)
  ansible.builtin.set_fact:
    instances: "{{ lookup('ian.main.osm_config', 'instances') }}"

- name: With a default
  ansible.builtin.debug:
    msg: "{{ lookup('ian.main.osm_config', 'kubernetes.nope', default=0) }}"
"""

RETURN = r"""
_raw:
  description: The values found, one per key.
  type: list
  elements: raw
"""

import json
import os

from ansible.errors import AnsibleLookupError
from ansible.plugins.lookup import LookupBase

from ansible_collections.ian.main.plugins.plugin_utils.osm import OsmError, config_path

_MISSING = object()


def _walk(data, key):
    """Walks a dotted key. Returns _MISSING if the path breaks off somewhere."""
    node = data
    for part in key.split("."):
        if isinstance(node, dict) and part in node:
            node = node[part]
        elif isinstance(node, list) and part.isdigit() and int(part) < len(node):
            node = node[int(part)]
        else:
            return _MISSING
    return node


class LookupModule(LookupBase):
    def _config_path(self):
        try:
            return config_path(self.get_option("path"))
        except OsmError as exc:
            raise AnsibleLookupError(str(exc)) from exc

    def run(self, terms, variables=None, **kwargs):
        self.set_options(var_options=variables, direct=kwargs)
        path = self._config_path()
        default = self.get_option("default")

        try:
            with open(path, encoding="utf-8") as fh:
                data = json.load(fh)
        except OSError as exc:
            raise AnsibleLookupError(f"failed to read {path}: {exc}") from exc
        except ValueError as exc:
            raise AnsibleLookupError(f"{path} is not valid JSON: {exc}") from exc

        result = []
        for key in terms:
            value = _walk(data, key)
            if value is _MISSING:
                if default is None:
                    raise AnsibleLookupError(f"key '{key}' not found in {path}")
                value = default
            result.append(value)
        return result
