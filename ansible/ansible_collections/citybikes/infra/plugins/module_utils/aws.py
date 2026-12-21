# -*- coding: utf-8 -*-
"""Shared by the AWS plugins: boto3 with the profile of infra/bootstrap/terraform.env, checked to be the project's
account (never this machine's default profile, which may be another account)."""

import os

from ansible.errors import AnsibleError


def session(region):
    import boto3

    profile, account = os.environ.get("AWS_PROFILE"), os.environ.get("TF_VAR_aws_account_id")
    if not profile or not account:
        raise AnsibleError("AWS_PROFILE and TF_VAR_aws_account_id must be set: source infra/bootstrap/terraform.env")
    aws = boto3.Session(region_name=region)
    found = aws.client("sts").get_caller_identity()["Account"]
    if found != account:
        raise AnsibleError("AWS_PROFILE %s is account %s, not the project's %s" % (profile, found, account))
    return aws


def region_of(config):
    return config["clouds"]["aws"]["location"]["regions"][config["region"]]
