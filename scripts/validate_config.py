#!/usr/bin/env python3
"""Validate the shared deployment configuration before Terraform planning."""

from __future__ import annotations

import argparse
import ipaddress
import json
import sys
from pathlib import Path

from jsonschema import Draft202012Validator, FormatChecker


ROOT = Path(__file__).resolve().parents[1]
SCHEMA_PATH = ROOT / "config/config.schema.json"


def fail(message: str) -> None:
    print(f"config validation error: {message}", file=sys.stderr)
    raise SystemExit(1)


def validate_cidrs(value: object, path: str = "config") -> None:
    if isinstance(value, dict):
        for key, child in value.items():
            child_path = f"{path}.{key}"
            if key in {"cidr", "source_ranges", "destination_ranges", "web_cidrs"}:
                values = child if isinstance(child, list) else [child]
                for cidr in values:
                    try:
                        ipaddress.ip_network(cidr, strict=False)
                    except (ValueError, TypeError):
                        fail(f"{child_path} contains an invalid CIDR: {cidr!r}")
            validate_cidrs(child, child_path)
    elif isinstance(value, list):
        for index, child in enumerate(value):
            validate_cidrs(child, f"{path}[{index}]")


def validate_semantics(config: dict) -> None:
    clouds = config["clouds"]
    default_cloud = config["defaults"]["cloud"]
    if default_cloud not in clouds:
        fail(f"defaults.cloud={default_cloud!r} has no matching clouds entry")

    for key, instance in config["instances"].items():
        cloud = instance.get("cloud", default_cloud)
        if cloud not in clouds:
            fail(f"instances.{key}.cloud={cloud!r} has no matching clouds entry")
        if cloud == "aws":
            provider = clouds[cloud]
            subnet = instance.get("subnet", provider["compute"]["defaults"]["subnet"])
            known_subnets = set(provider["network"]["public_subnets"]) | set(provider["network"]["private_subnets"])
            if subnet not in known_subnets:
                fail(f"instances.{key} references unknown AWS subnet {subnet!r}")

    for key, address_range in clouds.get("gcp", {}).get("cloud_sql", {}).get("private_service_access", {}).get("ranges", {}).items():
        try:
            ipaddress.ip_network(f"{address_range['address']}/{address_range['prefix_length']}", strict=False)
        except (ValueError, KeyError, TypeError):
            fail(f"clouds.gcp.cloud_sql.private_service_access.ranges.{key} is not a valid IPv4 range")

    # Configuration stores secret identifiers only; secret values belong in
    # the provider secret manager and are retrieved at deployment time.
    forbidden_keys = {"password", "token", "access_key", "client_secret", "private_key"}

    def inspect_keys(value: object, path: str = "config") -> None:
        if isinstance(value, dict):
            for key, child in value.items():
                if key.lower() in forbidden_keys:
                    fail(f"{path}.{key} must not contain a credential value")
                inspect_keys(child, f"{path}.{key}")
        elif isinstance(value, list):
            for index, child in enumerate(value):
                inspect_keys(child, f"{path}[{index}]")

    inspect_keys(config)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=ROOT / "config/config.json")
    args = parser.parse_args()
    config_path = args.config if args.config.is_absolute() else ROOT / args.config
    try:
        config = json.loads(config_path.read_text(encoding="utf-8"))
        schema = json.loads(SCHEMA_PATH.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        fail(str(exc))

    validator = Draft202012Validator(schema, format_checker=FormatChecker())
    errors = sorted(validator.iter_errors(config), key=lambda error: list(map(str, error.absolute_path)))
    if errors:
        for error in errors:
            location = ".".join(str(part) for part in error.absolute_path) or "<root>"
            print(f"config validation error: {location}: {error.message}", file=sys.stderr)
        raise SystemExit(1)

    validate_cidrs(config)
    validate_semantics(config)
    print(f"Configuration is valid: {config_path}")


if __name__ == "__main__":
    main()
