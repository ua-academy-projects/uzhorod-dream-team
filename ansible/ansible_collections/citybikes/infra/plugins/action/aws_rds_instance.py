# -*- coding: utf-8 -*-
"""Action plugin citybikes.infra.aws_rds_instance: is there an RDS instance of this name, and its address.
In AWS the address has a part made by AWS (<name>.<random>.<region>.rds.amazonaws.com): it is asked of AWS."""

from ansible.errors import AnsibleActionFail
from ansible.plugins.action import ActionBase

from ansible_collections.citybikes.infra.plugins.module_utils import aws


class ActionModule(ActionBase):
    TRANSFERS_FILES = False

    def run(self, tmp=None, task_vars=None):
        result = super().run(tmp, task_vars)
        _, args = self.validate_argument_spec(argument_spec=dict(
            name=dict(type="str", required=True),
            region=dict(type="str", required=True),
        ))
        rds = aws.session(args["region"]).client("rds")
        try:
            found = rds.describe_db_instances(DBInstanceIdentifier=args["name"])["DBInstances"]
        except rds.exceptions.DBInstanceNotFoundFault:
            found = []
        except Exception as error:
            raise AnsibleActionFail("RDS %s: %s" % (args["name"], error))
        address = found[0].get("Endpoint", {}).get("Address", "") if found else ""
        result.update(changed=False, exists=bool(found), address=address)
        return result
