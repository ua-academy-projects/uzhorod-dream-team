# -*- coding: utf-8 -*-
"""Action plugin citybikes.infra.azure_pg_password: the password of the PostgreSQL server <prefix>-pg (its admin,
the app's user) set to the value of a secret of the Key Vault <prefix>-kv. Terraform made the server with a
password nobody knows; Azure cannot tell the password back, so it is set at every run."""

import time

from ansible.errors import AnsibleActionFail
from ansible.plugins.action import ActionBase

from ansible_collections.citybikes.infra.plugins.module_utils import azure


class ActionModule(ActionBase):
    TRANSFERS_FILES = False

    def run(self, tmp=None, task_vars=None):
        result = super().run(tmp, task_vars)
        _, args = self.validate_argument_spec(argument_spec=dict(
            prefix=dict(type="str", required=True),
            password_secret=dict(type="str", required=True),
        ))
        prefix = args["prefix"]

        secret = azure.session(azure.VAULT).get(
            "%s/secrets/%s?api-version=7.4" % (azure.vault(prefix), args["password_secret"]), timeout=30)
        if not secret.ok:
            raise AnsibleActionFail("%s: %s" % (args["password_secret"], azure.error_of(secret)))
        password = secret.json()["value"]
        if password == "unset":
            raise AnsibleActionFail("%s has no value yet: run the secrets role first" % args["password_secret"])

        if self._task.check_mode:
            result.update(changed=True)
            return result

        arm = azure.session(azure.ARM)
        server = "%s/providers/Microsoft.DBforPostgreSQL/flexibleServers/%s-pg?api-version=2024-08-01" % (
            azure.resource_group(prefix), prefix)
        response = arm.patch(server, json={"properties": {"administratorLoginPassword": password}}, timeout=30)
        if not response.ok:
            raise AnsibleActionFail("%s-pg: %s" % (prefix, azure.error_of(response)))

        operation = response.headers.get("Azure-AsyncOperation")
        while operation:
            status = arm.get(operation, timeout=30).json().get("status")
            if status == "Succeeded":
                break
            if status in ("Failed", "Canceled"):
                raise AnsibleActionFail("%s-pg: setting the password %s" % (prefix, status.lower()))
            time.sleep(5)
        result.update(changed=True)
        return result
