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
    config["kubernetes"]["k3s"]["workers"]["ip_index"] = config["kubernetes"]["k3s"]["api_load_balancer"]["ip_index"]
    assert any("k3s-worker-1" in m and "already used" in m for m in errors_of(config))


def test_k3s_nodes_take_consecutive_addresses(config):
    nodes = validate_config.kubernetes_instances(config)
    assert sorted(nodes) == ["k3s-server-1", "k3s-server-2", "k3s-server-3", "k3s-worker-1"]
    assert [nodes[f"k3s-server-{n}"]["ip_index"] for n in (1, 2, 3)] == [20, 21, 22]
    assert nodes["k3s-worker-1"]["groups"] == ["k3s_workers"] and nodes["k3s-server-1"]["role"] == "k3s-server"


def test_next_k3s_node_clashing_with_a_vm(config):
    config["kubernetes"]["k3s"]["workers"]["count"] = 2  # k3s-worker-2 takes ip_index 24
    config["instances"]["fetcher"]["ip_index"] = 24
    assert any("already used" in m for m in errors_of(config))


def test_managed_engine_creates_no_k3s_vm(config):
    config["kubernetes"]["engine"] = "managed"
    assert validate_config.kubernetes_instances(config) == {}
    assert not any(key.startswith("k3s-") for key in validate_config.resolve_instances(config))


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
    config["kubernetes"]["k3s"]["servers"]["count"] = 2
    assert any("odd number of servers" in m for m in errors_of(config))


def test_one_k3s_server_is_allowed(config):
    config["kubernetes"]["k3s"]["servers"]["count"] = 1
    assert errors_of(config) == []


def test_k3s_needs_a_worker(config):
    config["kubernetes"]["k3s"]["workers"]["count"] = 0
    assert any("workers.count must be at least 1" in m for m in errors_of(config))


def test_k3s_stays_in_gcp(config):
    config["kubernetes"]["cloud"] = "aws"
    assert any("must be gcp for engine k3s" in m for m in errors_of(config))


def test_hand_written_vm_cannot_take_a_k3s_node_name(config):
    config["instances"]["k3s-worker-1"] = {"ip_index": 40}
    assert any("clash with the K3s nodes" in m for m in errors_of(config))


def test_k3s_port_names_must_not_repeat_ports(config):
    config["ports"]["kubelet"] = 10250
    assert any("repeats port names" in m for m in errors_of(config))


def test_pod_cidr_must_not_overlap_a_vm_network(config):
    config["kubernetes"]["pod_cidr"] = "10.10.0.0/16"
    assert any("kubernetes.pod_cidr" in m and "overlaps clouds.gcp.network.subnet.cidr" in m for m in errors_of(config))


def test_pod_and_service_ranges_must_differ(config):
    config["kubernetes"]["service_cidr"] = config["kubernetes"]["pod_cidr"]
    assert any("overlaps kubernetes.service_cidr" in m for m in errors_of(config))


def test_managed_pool_words_come_from_the_clusters_cloud(config):
    config["kubernetes"].update(engine="managed", cloud="azure")
    config["kubernetes"]["managed"]["node_pools"]["workers"]["size"] = "huge"
    assert any("node_pools.workers.size" in m and "clouds.azure.compute.sizes" in m for m in errors_of(config))


def test_aks_needs_exactly_one_system_pool(config):
    config["kubernetes"].update(engine="managed", cloud="azure")
    config["kubernetes"]["managed"]["node_pools"]["system"]["system"] = False
    assert any("exactly one node pool with system: true" in m for m in errors_of(config))


def test_aks_subnet_must_not_overlap_the_vms(config):
    config["kubernetes"].update(engine="managed", cloud="azure")
    config["clouds"]["azure"]["network"]["aks_subnet"] = config["clouds"]["azure"]["network"]["vm_subnet"]
    assert any("aks_subnet" in m and "overlaps" in m for m in errors_of(config))


def test_aks_takes_the_example_pools(config):
    config["kubernetes"].update(engine="managed", cloud="azure")
    assert errors_of(config) == []


def test_gke_needs_48_hours_of_maintenance(config):
    config["kubernetes"].update(engine="managed", cloud="gcp")
    config["kubernetes"]["managed"]["maintenance_window"]["days"] = ["sat"]
    assert any("48 hours" in m for m in errors_of(config))


def test_gke_takes_the_same_pools(config):
    config["kubernetes"].update(engine="managed", cloud="gcp")
    assert errors_of(config) == []


def test_gke_needs_a_free_control_plane_range(config):
    config["kubernetes"].update(engine="managed", cloud="gcp")
    del config["kubernetes"]["managed"]["control_plane_cidr"]
    assert any("control_plane_cidr is required" in m for m in errors_of(config))
    config["kubernetes"]["managed"]["control_plane_cidr"] = "10.42.0.0/28"
    assert any("control_plane_cidr" in m and "overlaps kubernetes.pod_cidr" in m for m in errors_of(config))


def test_eks_needs_two_zones(config):
    config["kubernetes"].update(engine="managed", cloud="aws")
    assert any("EKS needs private subnets in at least two" in m for m in errors_of(config))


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
    config["kubernetes"]["node_access"]["secrets"] = ["unknown"]
    assert any("node_access.secrets names 'unknown'" in m for m in errors_of(config))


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
