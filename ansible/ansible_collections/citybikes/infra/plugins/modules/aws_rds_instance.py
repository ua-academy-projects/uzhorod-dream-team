# -*- coding: utf-8 -*-
# The documentation of the action plugin citybikes.infra.aws_rds_instance (plugins/action/aws_rds_instance.py does the work).

DOCUMENTATION = r"""
module: aws_rds_instance
short_description: Is there an RDS instance of this name, and its address
description:
  - Who we are comes from AWS_PROFILE (infra/bootstrap/terraform.env); it must be the account TF_VAR_aws_account_id.
  - Changes nothing.
options:
  name:
    description: The RDS instance's identifier, e.g. citybikes-pg.
    type: str
    required: true
  region:
    description: Its region, e.g. eu-north-1.
    type: str
    required: true
requirements: [boto3]
"""

EXAMPLES = r"""
- name: The address of RDS
  citybikes.infra.aws_rds_instance:
    name: citybikes-pg
    region: eu-north-1
  register: db
"""

RETURN = r"""
exists:
  description: Whether the instance exists.
  type: bool
  returned: always
address:
  description: Its address (DNS name), "" when it does not exist.
  type: str
  returned: always
"""
