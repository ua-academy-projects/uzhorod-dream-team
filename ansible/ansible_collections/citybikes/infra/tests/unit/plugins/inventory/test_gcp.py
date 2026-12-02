"""Unit tests of the inventory plugin citybikes.infra.gcp, without GCP (gcp_compute and the inventory are faked).
Run from ansible/:  python -m pytest ansible_collections/citybikes/infra/tests/unit"""

import importlib.util
import os
import unittest
from unittest import mock

import yaml

# the plugin under test, loaded straight from its file (no package lookup: works with any sys.path)
PLUGIN_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), *[".."] * 4, "plugins", "inventory", "gcp.py")
spec = importlib.util.spec_from_file_location("gcp", PLUGIN_FILE)
gcp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gcp)

CONFIG = {
    "prefix": "citybikes",
    "default_cloud": "gcp",
    "ssh": {"user": "citybikes", "bastion_port": 505, "access_public_key_file": "~/.ssh/access.pub", "key_ttl_minutes": 15},
    "tls": {"vm": "ui", "domain": "example.org"},
    "app": {"queue_backend": "rabbitmq", "cache_backend": "redis"},
    "database": {"type": "managed", "vm": "db"},
    "vms": {
        "defaults": {"size": "small", "disk_gb": 10, "cloud_logging": True, "permissions": ["write_logs"]},
        "bastion": {"ip_index": 201, "size": "micro"},
        "instances": {
            "db": {"ip_index": 50, "disk_gb": 20, "services": ["redis"], "permissions": ["read_images"]},
            "ui": {"ip_index": 53, "services": ["ui", "cloudflared"], "cloud_logging": False},
            "fetcher": {"ip_index": 51, "cloud": "aws", "services": ["fetcher"]},
        },
    },
}


class FakeHost:
    def __init__(self, host_vars):
        self.vars = host_vars

    def get_vars(self):
        return self.vars


class FakeInventory:
    """Just enough of Ansible's inventory: hosts with their vars, groups."""

    def __init__(self, hosts):
        self.hosts = {name: FakeHost(dict(v)) for name, v in hosts.items()}
        self.groups, self.all_vars = {}, {}

    def get_host(self, name):
        return self.hosts[name]

    def add_group(self, group):
        self.groups.setdefault(group, [])

    def add_child(self, group, host):
        self.groups[group].append(host)

    def set_variable(self, name, key, value):
        (self.all_vars if name == "all" else self.hosts[name].vars)[key] = value


def listed(vm, private_ip, public_ip=""):
    """A host as gcp_compute adds it (the variables of our "compose")."""
    return {"vm": vm, "private_ip": private_ip, "public_ip": public_ip}


class DocumentationTests(unittest.TestCase):
    def test_the_documentation_is_yaml(self):
        # Ansible parses it before it runs the plugin: broken YAML here means no inventory at all
        for doc in (gcp.DOCUMENTATION, gcp.EXAMPLES):
            yaml.safe_load(doc)


class SettingsTests(unittest.TestCase):
    def test_gcp_compute_lists_only_our_vms_with_the_key(self):
        s = gcp.gcp_compute_settings("proj", "/keys/terraform.json")
        self.assertEqual(s["plugin"], "google.cloud.gcp_compute")
        self.assertEqual((s["projects"], s["service_account_file"]), (["proj"], "/keys/terraform.json"))
        self.assertEqual(s["filters"], ["labels.vm:*"])
        self.assertEqual(s["compose"]["vm"], "labels.vm")

    def test_own_values_replace_the_defaults_permissions_are_added(self):
        db = gcp.vm_settings(CONFIG, "db")
        self.assertEqual((db["size"], db["disk_gb"]), ("small", 20))
        self.assertEqual(db["permissions"], ["write_logs", "read_images"])
        self.assertFalse(gcp.vm_settings(CONFIG, "ui")["cloud_logging"])
        self.assertEqual(gcp.vm_settings(CONFIG, "ui")["secrets"], [])

    def test_the_cloud_of_a_vm_its_own_else_the_default_cloud(self):
        self.assertEqual(gcp.vm_settings(CONFIG, "db")["cloud"], "gcp")
        self.assertEqual(gcp.vm_settings(CONFIG, "fetcher")["cloud"], "aws")
        self.assertEqual(gcp.clouds_in_use(CONFIG), ["aws", "gcp"])

    def test_the_bastion_from_vms_bastion_in_this_cloud(self):
        bastion = gcp.vm_settings(CONFIG, "bastion")
        self.assertTrue(bastion["bastion"])
        self.assertEqual((bastion["ip_index"], bastion["size"], bastion["cloud"]), (201, "micro", "gcp"))
        self.assertEqual((bastion["services"], bastion["permissions"]), ([], ["write_logs"]))

    def test_groups_by_what_runs(self):
        settings = {name: gcp.vm_settings(CONFIG, name) for name in ["bastion", "db", "ui"]}
        self.assertEqual(gcp.groups_of(CONFIG, "bastion", settings["bastion"]), ["bastion"])
        self.assertEqual(gcp.groups_of(CONFIG, "db", settings["db"]), ["app"])
        self.assertEqual(gcp.groups_of(CONFIG, "ui", settings["ui"]), ["app", "frontend"])


class K3sTests(unittest.TestCase):
    K3S = {"version": "v1", "api_nlb_ip_index": 60, "api_local_port": 16443}
    NODES = {"control-1": {"ip_index": 61, "size": "medium", "k3s": "control_plane"}, "worker-1": {"ip_index": 71, "k3s": "worker"}}

    def config(self, **node):
        """CONFIG with the k3s nodes among vms.instances (node: extra settings of every node, e.g. cloud="aws")."""
        nodes = {name: dict(vm, **node) for name, vm in self.NODES.items()}
        return dict(CONFIG, k3s=self.K3S, vms=dict(CONFIG["vms"], instances=dict(CONFIG["vms"]["instances"], **nodes)))

    def test_the_nodes_are_the_vms_with_k3s(self):
        self.assertEqual(sorted(gcp.k3s_nodes(self.config())), ["control-1", "worker-1"])
        self.assertEqual(gcp.k3s_nodes(CONFIG), {})

    def test_a_node_is_a_vm_with_its_role_the_k3s_cloud_and_no_secrets(self):
        node = gcp.vm_settings(self.config(), "control-1")
        self.assertEqual((node["k3s"], node["cloud"], node["size"], node["secrets"]), ("control_plane", "gcp", "medium", []))
        self.assertEqual(gcp.vm_settings(self.config(), "worker-1")["size"], "small")   # vms.defaults

    def test_control_plane_and_workers_apart_all_in_k3s(self):
        config = self.config()
        self.assertEqual(gcp.groups_of(config, "control-1", gcp.vm_settings(config, "control-1")), ["k3s", "control_plane"])
        self.assertEqual(gcp.groups_of(config, "worker-1", gcp.vm_settings(config, "worker-1")), ["k3s", "workers"])

    def test_the_nodes_are_expected_in_their_cloud(self):
        self.assertIn("control-1", gcp.expected_vms(self.config()))
        self.assertNotIn("control-1", gcp.expected_vms(self.config(cloud="aws")))
        self.assertEqual(gcp.clouds_in_use(self.config(cloud="aws")), ["aws", "gcp"])

    def test_the_nodes_are_listed_with_their_groups(self):
        plugin = PluginTests().plugin({
            "citybikes-control-1": listed("control-1", "10.20.0.61"),
            "citybikes-worker-1": listed("worker-1", "10.20.0.71"),
            "citybikes-bastion": listed("bastion", "10.20.0.201", "34.1.2.3"),
        })
        plugin._describe_vms(self.config(), "/repo/.ssh_known_hosts")
        self.assertEqual(plugin.inventory.groups["control_plane"], ["citybikes-control-1"])
        self.assertEqual(plugin.inventory.groups["workers"], ["citybikes-worker-1"])
        self.assertEqual(plugin.inventory.hosts["citybikes-worker-1"].vars["ansible_host"], "10.20.0.71")


class SwitchTests(unittest.TestCase):
    def config(self, queue, cache, database):
        config = dict(CONFIG, app={"queue_backend": queue, "cache_backend": cache}, database={"type": database, "vm": "db"})
        config["vms"] = dict(CONFIG["vms"], instances=dict(CONFIG["vms"]["instances"], db={"ip_index": 50, "services": ["redis", "rabbitmq"]}))
        return config

    def test_now_everything_runs(self):
        config = self.config("rabbitmq", "redis", "managed")
        self.assertEqual(gcp.vm_settings(config, "db")["services"], ["redis", "rabbitmq"])
        self.assertEqual(gcp.expected_vms(config), ["bastion", "db", "ui"])

    def test_postgres_for_queue_and_cache_and_managed_no_db_vm(self):
        config = self.config("postgres", "postgres", "managed")
        self.assertEqual(gcp.vm_settings(config, "db")["services"], [])
        self.assertEqual(gcp.expected_vms(config), ["bastion", "ui"])

    def test_database_on_the_vm_gets_postgres_and_its_password(self):
        db = gcp.vm_settings(self.config("postgres", "postgres", "vm"), "db")
        self.assertEqual(db["services"], ["postgres"])
        self.assertIn("db-password", db["secrets"])

    def test_no_bastion_in_a_cloud_nobody_uses(self):
        config = dict(CONFIG, default_cloud="aws")
        config["vms"] = dict(CONFIG["vms"], instances={"fetcher": CONFIG["vms"]["instances"]["fetcher"]})
        self.assertEqual(gcp.expected_vms(config), [])

class ConnectionTests(unittest.TestCase):
    KEY = "-o IdentityFile=" + os.path.expanduser("~/.ssh/access.pub")
    KNOWN = "/repo/.ssh_known_hosts"

    def connect(self, bastion, ip):
        return gcp.connection(CONFIG["ssh"], {"bastion": bastion}, ip, "34.1.2.3", self.KNOWN, "citybikes-bastion")

    def test_the_bastion_directly_on_its_port_its_host_key_checked_by_name(self):
        c = self.connect(True, "10.20.0.201")
        self.assertEqual((c["ansible_host"], c["ansible_port"]), ("34.1.2.3", 505))
        self.assertNotIn("ansible_ssh_private_key_file", c)
        args = c["ansible_ssh_common_args"]
        self.assertIn(self.KEY, args)
        self.assertIn("-o IdentitiesOnly=yes", args)
        self.assertIn("-o StrictHostKeyChecking=yes -o UserKnownHostsFile=/repo/.ssh_known_hosts -o HostKeyAlias=citybikes-bastion", args)
        self.assertNotIn("ProxyCommand", args)

    def test_the_others_through_the_checked_bastion_their_own_keys_not_checked(self):
        c = self.connect(False, "10.20.0.50")
        self.assertEqual(c["ansible_host"], "10.20.0.50")
        self.assertNotIn("ansible_port", c)
        self.assertNotIn("ansible_ssh_private_key_file", c)
        args = c["ansible_ssh_common_args"]
        self.assertEqual(args.count(self.KEY), 2)
        self.assertIn('ProxyCommand="ssh -W %h:%p -q -p 505', args)
        self.assertIn("citybikes@34.1.2.3", args)
        self.assertNotIn("ForwardAgent", args)
        self.assertIn("-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null", args)   # the VM
        self.assertIn("HostKeyAlias=citybikes-bastion", args.split("ProxyCommand=")[1])      # the jump
        self.assertNotIn("accept-new", args)


class PluginTests(unittest.TestCase):
    def plugin(self, hosts):
        plugin = gcp.InventoryModule.__new__(gcp.InventoryModule)
        plugin.inventory, plugin.loader = FakeInventory(hosts), None
        return plugin

    def test_gcp_compute_gets_its_settings_in_a_file(self):
        seen = {}

        class FakeGcpCompute:
            def parse(self, inventory, loader, path, cache):
                with open(path) as f:
                    seen.update(yaml.safe_load(f))

        plugin = self.plugin({})
        with mock.patch.object(gcp.inventory_loader, "get", return_value=FakeGcpCompute()) as get:
            plugin._list_vms("proj", "/keys/terraform.json")
        get.assert_called_once_with("google.cloud.gcp_compute")
        self.assertEqual(seen["projects"], ["proj"])

    def test_every_vm_gets_groups_settings_and_connection(self):
        plugin = self.plugin({
            "citybikes-db": listed("db", "10.20.0.50"),
            "citybikes-ui": listed("ui", "10.20.0.53"),
            "citybikes-bastion": listed("bastion", "10.20.0.201", "34.1.2.3"),
        })
        plugin._describe_vms(CONFIG, "/repo/.ssh_known_hosts")
        inv = plugin.inventory
        self.assertEqual(inv.groups, {"app": ["citybikes-db", "citybikes-ui"], "frontend": ["citybikes-ui"], "bastion": ["citybikes-bastion"]})
        db = inv.hosts["citybikes-db"].vars
        self.assertEqual((db["citybikes_vm"]["disk_gb"], db["citybikes_vm"]["cloud"]), (20, "gcp"))
        self.assertEqual(db["ansible_host"], "10.20.0.50")
        self.assertIn("citybikes@34.1.2.3", db["ansible_ssh_common_args"])
        bastion = inv.hosts["citybikes-bastion"].vars
        self.assertEqual((bastion["ansible_host"], bastion["ansible_port"]), ("34.1.2.3", 505))
        self.assertTrue(bastion["citybikes_vm"]["bastion"])

    def test_a_vm_that_config_puts_in_another_cloud_is_left_out(self):
        plugin = self.plugin({
            "citybikes-fetcher": listed("fetcher", "10.20.0.51"),
            "citybikes-bastion": listed("bastion", "10.20.0.201", "34.1.2.3"),
        })
        with mock.patch.object(gcp.display, "warning") as warning:
            plugin._describe_vms(CONFIG, "/repo/.ssh_known_hosts")
        self.assertNotIn("citybikes_vm", plugin.inventory.hosts["citybikes-fetcher"].vars)
        self.assertIn("vm=fetcher", warning.call_args[0][0])

    def test_no_bastion_in_gcp_no_connection(self):
        plugin = self.plugin({"citybikes-db": listed("db", "10.20.0.50")})
        plugin._describe_vms(CONFIG, "/repo/.ssh_known_hosts")
        self.assertNotIn("ansible_host", plugin.inventory.hosts["citybikes-db"].vars)
        self.assertIn("citybikes_vm", plugin.inventory.hosts["citybikes-db"].vars)


if __name__ == "__main__":
    unittest.main()