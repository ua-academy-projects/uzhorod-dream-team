# -*- coding: utf-8 -*-
# The documentation of the action plugin citybikes.infra.azure_pg_password (plugins/action/azure_pg_password.py does the work).

DOCUMENTATION = r"""
module: azure_pg_password
short_description: The password of the PostgreSQL server <prefix>-pg, from a secret of the Key Vault <prefix>-kv
description:
  - Sets the password of the server's admin login (config.json app.db_user, the app's user) to the secret's value.
  - Azure cannot tell the password back, so it is set at every run (always changed).
  - Who we are comes from ARM_* (the service principal of infra/bootstrap).
options:
  prefix:
    description: The prefix of config.json (the server is <prefix>-pg, the vault <prefix>-kv).
    type: str
    required: true
  password_secret:
    description: The secret that holds the password, e.g. citybikes-db-password.
    type: str
    required: true
requirements: [requests]
"""

EXAMPLES = r"""
- name: The app's database password
  citybikes.infra.azure_pg_password:
    prefix: citybikes
    password_secret: citybikes-db-password
"""
