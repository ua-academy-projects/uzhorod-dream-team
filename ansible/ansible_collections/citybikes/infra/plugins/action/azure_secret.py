# -*- coding: utf-8 -*-
"""Action plugin citybikes.infra.azure_secret: the value of a secret in the Key Vault <prefix>-kv.
A new version only when the value differs, with the tags of the latest one (they mark it as the project's).
It never creates a secret: Terraform makes them ("unset"), only their values are ours."""

from ansible.errors import AnsibleActionFail
from ansible.plugins.action import ActionBase

from ansible_collections.citybikes.infra.plugins.module_utils import azure


class ActionModule(ActionBase):
    TRANSFERS_FILES = False

    def run(self, tmp=None, task_vars=None):
        result = super().run(tmp, task_vars)
        _, args = self.validate_argument_spec(argument_spec=dict(
            prefix=dict(type="str", required=True),
            name=dict(type="str", required=True),
            value=dict(type="str", required=True, no_log=True),
        ))
        session = azure.session(azure.VAULT)
        url = "%s/secrets/%s?api-version=7.4" % (azure.vault(args["prefix"]), args["name"])

        latest = session.get(url, timeout=30)
        if not latest.ok:
            raise AnsibleActionFail("%s: %s" % (args["name"], azure.error_of(latest)))
        if latest.json()["value"] == args["value"]:
            result.update(changed=False)
            return result

        if not self._task.check_mode:
            new = session.put(url, json={"value": args["value"], "tags": latest.json().get("tags", {})}, timeout=30)
            if not new.ok:
                raise AnsibleActionFail("%s: %s" % (args["name"], azure.error_of(new)))
        result.update(changed=True)
        return result
