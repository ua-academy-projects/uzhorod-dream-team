# -*- coding: utf-8 -*-
"""Azure for the plugins of citybikes.infra: the REST APIs with the service principal of infra/bootstrap
(its ARM_* variables in terraform.env), the same one Terraform uses."""

import os

import requests

from ansible.errors import AnsibleError

ARM = "https://management.azure.com"
VAULT = "https://vault.azure.net"


def env(name):
    value = os.environ.get(name)
    if not value:
        raise AnsibleError("%s is not set: source infra/bootstrap/terraform.env" % name)
    return value


def session(resource):
    """A requests session logged in to one Azure API (ARM or VAULT)."""
    response = requests.post(
        "https://login.microsoftonline.com/%s/oauth2/v2.0/token" % env("ARM_TENANT_ID"),
        data={
            "grant_type": "client_credentials",
            "client_id": env("ARM_CLIENT_ID"),
            "client_secret": env("ARM_CLIENT_SECRET"),
            "scope": resource + "/.default",
        },
        timeout=30,
    )
    if not response.ok:
        raise AnsibleError("Azure login: %s" % error_of(response))
    logged_in = requests.Session()
    logged_in.headers["Authorization"] = "Bearer " + response.json()["access_token"]
    return logged_in


def resource_group(prefix):
    """Everything of the project in Azure lives in the resource group named like the prefix."""
    return "%s/subscriptions/%s/resourceGroups/%s" % (ARM, env("ARM_SUBSCRIPTION_ID"), prefix)


def vault(prefix):
    return "https://%s-kv.vault.azure.net" % prefix


def error_of(response):
    """Azure's own message, never the request (it may hold a value)."""
    try:
        body = response.json()
        return body.get("error_description") or body["error"]["message"]
    except (ValueError, KeyError, TypeError):
        return "HTTP %s" % response.status_code
