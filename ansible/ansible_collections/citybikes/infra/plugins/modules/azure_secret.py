# -*- coding: utf-8 -*-
# The documentation of the action plugin citybikes.infra.azure_secret (plugins/action/azure_secret.py does the work).

DOCUMENTATION = r"""
module: azure_secret
short_description: The value of a secret in the Key Vault <prefix>-kv
description:
  - Adds a new version only when the value differs from the latest one, keeping its tags.
  - The secret must exist already. This module never creates one, it fills it in.
  - Who we are comes from ARM_* (the service principal of infra/bootstrap).
  - The value is never shown or returned.
options:
  prefix:
    description: The prefix of config.json (the vault is <prefix>-kv).
    type: str
    required: true
  name:
    description: The name of the secret, e.g. citybikes-db-password.
    type: str
    required: true
  value:
    description: Its value.
    type: str
    required: true
requirements: [requests]
"""

EXAMPLES = r"""
- name: The password of the database
  citybikes.infra.azure_secret:
    prefix: citybikes
    name: citybikes-db-password
    value: "{{ db_password }}"
  no_log: true
"""
