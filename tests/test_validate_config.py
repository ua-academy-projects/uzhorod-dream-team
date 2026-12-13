"""Tests for scripts/validate_config.py, run against the committed config.example.json."""

from __future__ import annotations

import copy
import importlib.util
import json
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("validate_config", ROOT / "scripts/validate_config.py")
validate_config = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(validate_config)


@pytest.fixture
def config() -> dict:
    return json.loads((ROOT / "config.example.json").read_text(encoding="utf-8"))


def errors_of(config: dict) -> list[str]:
    return validate_config.coherence_errors(config)


def test_example_config_is_valid(config):
    assert errors_of(config) == []
    validate_config.validate_semantics(config)  # raises SystemExit on any problem


def test_example_matches_the_schema(config):
    schema = json.loads((ROOT / "config.schema.json").read_text(encoding="utf-8"))
    validator = validate_config.Draft202012Validator(schema, format_checker=validate_config.FormatChecker())
    assert list(validator.iter_errors(config)) == []


def test_unknown_size_names_the_known_words(config):
    config["instances"]["fetcher"]["size"] = "huge"
    [message] = errors_of(config)
    assert "instances.fetcher.size = 'huge'" in message and "medium, micro, small" in message


def test_words_are_checked_in_the_vms_own_cloud(config):
    # "ubuntu-24.04" exists in both clouds, "debian" in neither.
    config["instances"]["aws-ui"]["os"] = "debian"
    assert any("instances.aws-ui.os" in m and "clouds.aws.compute.images" in m for m in errors_of(config))


def test_unknown_disk_type(config):
    config["instances"]["postgres"]["boot_disk"] = {"type": "tape"}
    assert any("instances.postgres.boot_disk.type" in m for m in errors_of(config))


def test_duplicate_ip_index(config):
    config["instances"]["history"]["ip_index"] = config["instances"]["fetcher"]["ip_index"]
    assert any("already used by instances.fetcher" in m for m in errors_of(config))


def test_ip_index_clashing_with_the_load_balancer(config):
    config["instances"]["k3s-worker-1"]["ip_index"] = config["clouds"]["gcp"]["internal_load_balancers"]["k3s-api"]["ip_index"]
    assert any("k3s-worker-1" in m and "already used" in m for m in errors_of(config))


@pytest.mark.parametrize("index", [0, 1, 254, 255, 999])
def test_ip_index_outside_the_usable_gcp_range(config, index):
    config["instances"]["fetcher"]["ip_index"] = index
    assert any("instances.fetcher: ip_index" in m and "outside" in m for m in errors_of(config))


def test_aws_reserves_the_first_four_addresses(config):
    config["instances"]["aws-fetcher"]["ip_index"] = 3
    assert any("instances.aws-fetcher" in m and "usable 4..254" in m for m in errors_of(config))


def test_same_ip_index_in_different_clouds_is_fine(config):
    config["instances"]["aws-fetcher"]["ip_index"] = config["instances"]["fetcher"]["ip_index"]
    assert errors_of(config) == []


def test_even_number_of_k3s_servers(config):
    del config["instances"]["k3s-server-3"]
    assert any("odd number of servers" in m for m in errors_of(config))


def test_one_k3s_server_is_allowed(config):
    for key in ("k3s-server-2", "k3s-server-3"):
        del config["instances"][key]
    assert errors_of(config) == []


def test_k3s_nodes_stay_in_gcp(config):
    config["instances"]["k3s-worker-1"]["cloud"] = "aws"
    assert any("must be in GCP" in m and "k3s-worker-1" in m for m in errors_of(config))


def test_bastion_name_is_reserved(config):
    config["instances"]["bastion"] = copy.deepcopy(config["instances"]["fetcher"])
    config["instances"]["bastion"].pop("ip_index")
    assert any("reserved" in m for m in errors_of(config))


def test_credentials_are_refused(config):
    config["application"]["password"] = "hunter2"
    with pytest.raises(SystemExit):
        validate_config.validate_semantics(config)


def test_service_vm_cannot_carry_permissions(config):
    config["instances"]["fetcher"]["permissions"] = ["read_images"]
    with pytest.raises(SystemExit):
        validate_config.validate_semantics(config)


def test_node_secrets_must_name_services(config):
    config["profiles"]["k3s-worker"]["secrets"] = ["unknown"]
    with pytest.raises(SystemExit):
        validate_config.validate_semantics(config)


def test_bastion_words_merge_with_cloud_settings(config):
    config["bastion"]["size"] = "huge"
    with pytest.raises(SystemExit):
        validate_config.validate_semantics(config)


def test_azure_reserves_the_first_four_addresses(config):
    config["instances"]["azure-fetcher"]["ip_index"] = 3
    [message] = errors_of(config)
    assert "azure" in message


def test_azure_ip_index_clashing_with_its_bastion(config):
    config["instances"]["azure-fetcher"]["ip_index"] = config["clouds"]["azure"]["compute"]["bastion"]["ip_index"]
    [message] = errors_of(config)
    assert "already used" in message


def test_azure_database_network_must_not_overlap_the_vm_network(config):
    config["clouds"]["azure"]["database"]["cidr"] = "10.30.5.0/24"
    [message] = errors_of(config)
    assert "overlaps" in message


def test_gcp_zone_must_be_in_the_region(config):
    config["clouds"]["gcp"]["zone"] = "us-central1-a"
    [message] = errors_of(config)
    assert "clouds.gcp.zone" in message


def test_gcp_subnet_must_be_in_the_region(config):
    config["clouds"]["gcp"]["network"]["subnet"]["region"] = "us-central1"
    [message] = errors_of(config)
    assert "clouds.gcp.network.subnet.region" in message


def test_gcp_database_cannot_be_rds(config):
    config["clouds"]["gcp"]["database"]["provider"] = "rds"
    [message] = errors_of(config)
    assert "clouds.gcp.database.provider" in message


def test_gcp_vm_zone_must_be_in_the_region(config):
    config["instances"]["fetcher"]["zone"] = "us-central1-b"
    [message] = errors_of(config)
    assert "instances.fetcher.zone" in message


def test_gcp_firewall_rule_port_keys_must_exist(config):
    config["clouds"]["gcp"]["firewall"]["rules"][0]["allowed"][0]["port_keys"] = ["nope"]
    with pytest.raises(SystemExit):
        validate_config.validate_semantics(config)
