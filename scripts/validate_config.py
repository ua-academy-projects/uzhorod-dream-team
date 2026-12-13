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
SCHEMA_PATH = ROOT / "config.schema.json"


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


# Addresses a cloud keeps for itself in every subnet (network, gateway, DNS, broadcast).
RESERVED_HOSTS = {"gcp": (2, 2), "aws": (4, 1), "azure": (4, 1)}  # (first usable index, hosts kept at the end)


def resolve_instances(config: dict) -> dict:
    """config.json instances with their profile expanded (instance fields win), like modules/vm-config."""
    profiles = config.get("profiles", {})
    return {
        key: {**profiles.get(instance.get("profile"), {}), **{k: v for k, v in instance.items() if k != "profile"}}
        for key, instance in config["instances"].items()
    }


def coherence_errors(config: dict) -> list[str]:
    """Checks that need the whole configuration at once; JSON Schema cannot express them."""
    errors: list[str] = []
    clouds = config["clouds"]
    default_cloud = config["defaults"]["cloud"]
    instances = resolve_instances(config)

    def vocabulary(cloud: str, kind: str) -> dict:
        return clouds.get(cloud, {}).get("compute", {}).get(kind, {})

    def check_word(cloud: str, kind: str, word: str | None, where: str) -> None:
        if word is not None and word not in vocabulary(cloud, kind):
            known = ", ".join(sorted(vocabulary(cloud, kind))) or "none"
            errors.append(f"{where} = {word!r} is not in clouds.{cloud}.compute.{kind} (known: {known})")

    # 1. Cloud-neutral words exist in the vocabulary of the cloud that will build the VM.
    for cloud, provider in clouds.items():
        compute = provider.get("compute", {})
        defaults = compute.get("defaults", {})
        check_word(cloud, "sizes", defaults.get("size"), f"clouds.{cloud}.compute.defaults.size")
        check_word(cloud, "images", defaults.get("os"), f"clouds.{cloud}.compute.defaults.os")
        check_word(cloud, "disk_types", defaults.get("boot_disk", {}).get("type"), f"clouds.{cloud}.compute.defaults.boot_disk.type")
        bastion = {**config.get("bastion", {}), **compute.get("bastion", {})}
        check_word(cloud, "sizes", bastion.get("size"), f"clouds.{cloud}.compute.bastion.size")
        check_word(cloud, "images", bastion.get("os"), f"clouds.{cloud}.compute.bastion.os")
        check_word(cloud, "disk_types", bastion.get("boot_disk", {}).get("type"), f"clouds.{cloud}.compute.bastion.boot_disk.type")
    for key, vm in instances.items():
        cloud = vm.get("cloud", default_cloud)
        check_word(cloud, "sizes", vm.get("size"), f"instances.{key}.size")
        check_word(cloud, "images", vm.get("os"), f"instances.{key}.os")
        check_word(cloud, "disk_types", vm.get("boot_disk", {}).get("type"), f"instances.{key}.boot_disk.type")
        for name, disk in vm.get("data_disks", {}).items():
            check_word(cloud, "disk_types", disk.get("type", "standard"), f"instances.{key}.data_disks.{name}.type")

    # 2. "bastion" is built by Terraform itself in every cloud in use.
    for key, vm in instances.items():
        if key == "bastion" or vm.get("resource_key") == "bastion":
            errors.append(f"instances.{key}: the name \"bastion\" is reserved for the bastion Terraform builds")

    # 3. Every ip_index fits its subnet and is used once per subnet.
    taken: dict[str, dict[int, str]] = {}

    def place(cloud: str, cidr: str | None, index: int | None, owner: str) -> None:
        if index is None or cidr is None:
            return
        network = ipaddress.ip_network(cidr, strict=False)
        first, kept_at_end = RESERVED_HOSTS[cloud]
        last = network.num_addresses - 1 - kept_at_end
        if not first <= index <= last:
            errors.append(f"{owner}: ip_index {index} is outside {cidr} (usable {first}..{last} in {cloud})")
            return
        other = taken.setdefault(cidr, {}).get(index)
        if other:
            errors.append(f"{owner}: ip_index {index} in {cidr} is already used by {other}")
        taken[cidr][index] = owner

    gcp_cidr = clouds.get("gcp", {}).get("network", {}).get("subnet", {}).get("cidr")
    aws = clouds.get("aws", {})
    aws_subnets = {**aws.get("network", {}).get("public_subnets", {}), **aws.get("network", {}).get("private_subnets", {})}
    place("gcp", gcp_cidr, clouds.get("gcp", {}).get("compute", {}).get("bastion", {}).get("ip_index"), "clouds.gcp.compute.bastion")
    azure_vm_subnet = clouds.get("azure", {}).get("network", {}).get("vm_subnet")
    azure = clouds.get("azure", {})
    database_cidr = azure.get("database", {}).get("cidr")
    if database_cidr and azure.get("network", {}).get("cidr"):
        if ipaddress.ip_network(database_cidr, strict=False).overlaps(ipaddress.ip_network(azure["network"]["cidr"], strict=False)):
            errors.append(f"clouds.azure.database.cidr {database_cidr} overlaps clouds.azure.network.cidr (the two networks are peered)")
    place("azure", azure_vm_subnet, clouds.get("azure", {}).get("compute", {}).get("bastion", {}).get("ip_index"), "clouds.azure.compute.bastion")
    for name, balancer in clouds.get("gcp", {}).get("internal_load_balancers", {}).items():
        place("gcp", gcp_cidr, balancer.get("ip_index"), f"clouds.gcp.internal_load_balancers.{name}")
    for key, vm in instances.items():
        cloud = vm.get("cloud", default_cloud)
        if cloud == "gcp":
            place("gcp", gcp_cidr, vm.get("ip_index"), f"instances.{key}")
        elif cloud == "aws":
            subnet = vm.get("subnet", aws.get("compute", {}).get("defaults", {}).get("subnet"))
            place("aws", aws_subnets.get(subnet, {}).get("cidr"), vm.get("ip_index"), f"instances.{key}")
        elif cloud == "azure":
            place("azure", azure_vm_subnet, vm.get("ip_index"), f"instances.{key}")

    # 4. GCP: a GCP database provider, and the zone and the subnet in the configured region.
    gcp = clouds.get("gcp")
    if gcp:
        if gcp["database"]["provider"] not in ("cloud_sql", "container"):
            errors.append(f"clouds.gcp.database.provider {gcp['database']['provider']!r} must be cloud_sql or container")
        if not gcp["zone"].startswith(gcp["region"] + "-"):
            errors.append(f"clouds.gcp.zone {gcp['zone']!r} is not in clouds.gcp.region {gcp['region']!r}")
        subnet_region = gcp["network"]["subnet"].get("region", gcp["region"])
        if subnet_region != gcp["region"]:
            errors.append(f"clouds.gcp.network.subnet.region {subnet_region!r} differs from clouds.gcp.region {gcp['region']!r}")
        for key, vm in instances.items():
            if vm.get("cloud", default_cloud) == "gcp" and "zone" in vm and not vm["zone"].startswith(gcp["region"] + "-"):
                errors.append(f"instances.{key}.zone {vm['zone']!r} is not in clouds.gcp.region {gcp['region']!r}")

    # 5. K3s: an etcd quorum needs an odd number of servers, and the cluster lives in GCP.
    node_groups = set(clouds.get("gcp", {}).get("kubernetes", {}).get("node_groups", []))
    k3s_nodes = {key: vm for key, vm in instances.items() if node_groups & set(vm.get("groups", []))}
    servers = [key for key, vm in k3s_nodes.items() if "k3s_servers" in vm.get("groups", [])]
    if k3s_nodes and len(servers) % 2 == 0:
        errors.append(f"K3s needs an odd number of servers (1, 3, 5) for the etcd quorum; found {len(servers)}: {', '.join(sorted(servers))}")
    outside = sorted(key for key, vm in k3s_nodes.items() if vm.get("cloud", default_cloud) != "gcp")
    if outside:
        errors.append(f"every K3s node must be in GCP (clouds.gcp.kubernetes); not in GCP: {', '.join(outside)}")

    return errors


def validate_semantics(config: dict) -> None:
    clouds = config["clouds"]
    default_cloud = config["defaults"]["cloud"]
    if default_cloud not in clouds:
        fail(f"defaults.cloud={default_cloud!r} has no matching clouds entry")

    profiles = config.get("profiles", {})
    resolved = {}
    for key, instance in config["instances"].items():
        profile = instance.get("profile")
        if profile is not None and profile not in profiles:
            fail(f"instances.{key}.profile={profile!r} is not in profiles")
        resolved[key] = {**profiles.get(profile, {}), **{k: v for k, v in instance.items() if k != "profile"}}
        # Same default as terraform/modules/vm-config: profile name, resource_key, instance key.
        resolved[key].setdefault("role", profile or instance.get("resource_key", key))

    # Cross references that JSON Schema cannot express.
    ports = set(config["ports"])
    network_groups = {"bastion"}
    for key, instance in resolved.items():
        network_groups.add(instance["role"])
    for index, flow in enumerate(config.get("network_flows", [])):
        where = f"network_flows[{index}] ({flow['name']})"
        for port_key in flow["port_keys"]:
            if port_key not in ports:
                fail(f"{where} uses port key {port_key!r} that is not in ports")
        for group in flow["from"] + [g for g in flow["to"] if g != "*"]:
            if group not in network_groups:
                fail(f"{where} names role {group!r} that no instance has")
        if "*" in flow["to"] and len(flow["to"]) > 1:
            fail(f"{where}: \"*\" must be the only target")
    # permissions/secrets on a VM belong to the shared Kubernetes node identity.
    node_groups = set(clouds.get("gcp", {}).get("kubernetes", {}).get("node_groups", []))
    for key, instance in resolved.items():
        if not (instance.get("permissions") or instance.get("secrets")):
            continue
        if not node_groups & set(instance.get("groups", [])):
            fail(f"instances.{key}: permissions/secrets apply to Kubernetes nodes; set services.<name>.permissions for a service VM")
        for service in instance.get("secrets", []):
            if service not in config["services"]:
                fail(f"instances.{key}.secrets names {service!r} that is not in services")
    for rule in clouds.get("gcp", {}).get("firewall", {}).get("rules", []):
        for allowed in rule.get("allowed", []):
            for port_key in allowed.get("port_keys", []):
                if port_key not in ports:
                    fail(f"clouds.gcp.firewall.rules ({rule['name']}) uses port key {port_key!r} that is not in ports")
    names = [flow["name"] for flow in config.get("network_flows", [])]
    if len(names) != len(set(names)):
        fail("network_flows names must be unique")
    for name, balancer in clouds.get("gcp", {}).get("internal_load_balancers", {}).items():
        if balancer["port_key"] not in ports:
            fail(f"clouds.gcp.internal_load_balancers.{name}.port_key={balancer['port_key']!r} is not in ports")

    for key, instance in resolved.items():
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

    for message in coherence_errors(config):
        fail(message)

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
    parser.add_argument("--config", type=Path, default=ROOT / "config.json")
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
