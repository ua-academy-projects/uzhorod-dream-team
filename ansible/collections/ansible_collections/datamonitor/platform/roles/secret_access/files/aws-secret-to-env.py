#!/usr/bin/env python3
"""Fetch an AWS secret and atomically write it without returning it to Ansible."""

import argparse
import json
import os
import re
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--region", required=True)
    parser.add_argument("--secret-id", required=True)
    parser.add_argument("--destination", required=True)
    parser.add_argument("--endpoints-json", default="[]")
    args = parser.parse_args()

    endpoints = json.loads(args.endpoints_json)
    result = subprocess.run(
        [
            "aws", "secretsmanager", "get-secret-value",
            "--region", args.region,
            "--secret-id", args.secret_id,
            "--query", "SecretString",
            "--output", "text",
            "--no-cli-pager",
        ],
        check=True,
        capture_output=True,
        text=True,
    )
    environment = result.stdout
    if not environment.strip() or environment.strip() == "None":
        raise SystemExit("The service environment secret must not be empty.")

    for endpoint in endpoints:
        variable = endpoint["variable"]
        schemes = endpoint["schemes"]
        if not re.fullmatch(r"[A-Z][A-Z0-9_]*", variable) or not schemes:
            raise SystemExit("Invalid endpoint override configuration.")
        scheme_pattern = "|".join(re.escape(scheme) for scheme in schemes)
        pattern = re.compile(
            rf"(?m)^({re.escape(variable)}=[\"']?(?:{scheme_pattern})://)"
            rf"([^/?#\"'\s]*@)?[^/?#\"'\s]+(.*)$"
        )
        matches = list(pattern.finditer(environment))
        if len(matches) != 1:
            raise SystemExit(
                "The environment must contain exactly one supported URL "
                "for each configured endpoint."
            )
        environment = pattern.sub(
            lambda match: (
                match.group(1)
                + (match.group(2) or "")
                + f"{endpoint['host']}:{endpoint['port']}"
                + match.group(3)
            ),
            environment,
            count=1,
        )

    destination = os.path.abspath(args.destination)
    parent = os.path.dirname(destination)
    os.makedirs(parent, mode=0o700, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=".datamonitor-env-", dir=parent)
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as output:
            output.write(environment)
        with open(temporary, "rb") as source:
            new_content = source.read()
        try:
            with open(destination, "rb") as existing:
                if existing.read() == new_content:
                    os.unlink(temporary)
                    print("unchanged")
                    return
        except FileNotFoundError:
            pass
        os.replace(temporary, destination)
        os.chmod(destination, 0o600)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)
    print("changed")


if __name__ == "__main__":
    main()
