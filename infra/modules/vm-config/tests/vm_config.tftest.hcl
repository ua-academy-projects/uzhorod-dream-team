# Offline tests of the resolver: no providers, no credentials.
# Run: terraform -chdir=infra/modules/vm-config init && terraform -chdir=infra/modules/vm-config test

variables {
  configuration = jsondecode(file("tests/words.json"))
}

run "words_become_each_clouds_values" {
  command = plan

  assert {
    condition     = output.instances["fetcher"].machine_type == "e2-small" && output.instances["history"].machine_type == "t3.xlarge"
    error_message = "The size word must map to the machine type of the VM's own cloud."
  }
  assert {
    condition     = output.instances["fetcher"].image == "projects/ubuntu-os-cloud/global/images/family/ubuntu-2404-lts-amd64"
    error_message = "On GCP the os word must become the image path."
  }
  assert {
    condition     = output.instances["history"].image == "ubuntu"
    error_message = "On AWS the os word must stay the key of compute.images (the AMI filter)."
  }
  assert {
    condition     = output.instances["fetcher"].boot_disk.type == "pd-ssd" && output.instances["history"].boot_disk.type == "gp3"
    error_message = "The disk word must map to each cloud's disk type."
  }
}

run "ip_index_becomes_an_address_in_the_vms_subnet" {
  command = plan

  assert {
    condition     = output.instances["fetcher"].network_ip == "10.10.0.12" && output.instances["history"].network_ip == "10.20.0.10"
    error_message = "ip_index must be a host of the GCP subnet or of the AWS VM's subnet."
  }
  assert {
    condition     = output.gcp_bastion["bastion"].network_ip == "10.10.0.11" && output.gcp_load_balancer_addresses["api"] == "10.10.0.30"
    error_message = "The bastion and the load balancers use ip_index too."
  }
  assert {
    condition     = length(output.fixed_ips.gcp) == length(distinct(output.fixed_ips.gcp))
    error_message = "The example has no duplicate address."
  }
}

run "profile_gives_defaults_and_the_instance_wins" {
  command = plan

  assert {
    condition     = contains(output.instances["worker-1"].groups, "k3s_workers") && output.instances["worker-1"].machine_type == "e2-small"
    error_message = "The instance's size must override the profile's size; the profile's groups stay."
  }
}

run "unknown_words_are_marked_invalid" {
  command = plan

  assert {
    condition = (
      output.instances["broken"].machine_type == "INVALID" &&
      output.instances["broken"].image == "INVALID" &&
      output.instances["broken"].boot_disk.type == "INVALID" &&
      output.instances["broken"].network_ip == "INVALID"
    )
    error_message = "Unknown size, os, disk type and an ip_index outside the subnet must resolve to INVALID for the root's checks."
  }
}

run "network_flows_compile_for_both_clouds" {
  command = plan

  assert {
    condition     = contains([for rule in output.gcp_firewall_rules : rule.name], "allow-history-fetcher")
    error_message = "A flow must become a GCP firewall rule named allow-<flow>."
  }
  assert {
    condition     = output.aws_rules["history_fetcher"].port == 8000 && output.aws_rules["history_fetcher"].target == "fetcher"
    error_message = "A flow must become an AWS security group rule <source>_<port key>."
  }
}

run "k3s_nodes_come_from_counts" {
  command = plan

  variables {
    configuration = merge(jsondecode(file("tests/words.json")), {
      kubernetes = {
        engine      = "k3s", cloud = "gcp", namespace = "app", pod_cidr = "10.42.0.0/16", service_cidr = "10.43.0.0/16"
        node_access = { permissions = ["read_images"], secrets = [] }
        k3s = {
          version           = "v1.37.2+k3s1", node_account_id = "k3s-nodes"
          servers           = { count = 3, ip_index = 40 }, workers = { count = 2, ip_index = 43, size = "large" }
          api_load_balancer = { ip_index = 50 }
          ports             = { k3s_api = 6443, etcd_client = 2379, etcd_peer = 2380, kubelet = 10250, flannel_vxlan = 8472 }
        }
      }
    })
  }

  assert {
    condition     = output.instances["k3s-server-3"].network_ip == "10.10.0.42" && output.instances["k3s-worker-2"].network_ip == "10.10.0.44"
    error_message = "Each next node must take the next address after the set's ip_index."
  }
  assert {
    condition     = output.instances["k3s-worker-1"].machine_type == "e2-standard-4" && output.instances["k3s-server-1"].machine_type == "e2-small"
    error_message = "A node set's size word must apply to its nodes only."
  }
  assert {
    condition     = contains(output.gcp_instances["k3s-server-1"].tags, "k3s-server-service") && output.gcp_load_balancer_addresses["k3s-api"] == "10.10.0.50"
    error_message = "Nodes must carry their role tag and the API load balancer must get its address."
  }
  assert {
    condition     = contains([for rule in output.gcp_firewall_rules : rule.name], "allow-k3s-etcd") && output.ports.k3s_api == 6443
    error_message = "The K3s flows and ports must join the configured ones."
  }
  assert {
    condition     = length(output.k3s_node_keys) == 5 && output.k3s_node_identity_config.account_id == "k3s-nodes"
    error_message = "Every generated node shares the node identity."
  }
}

run "managed_cluster_creates_no_vm_and_translates_pools" {
  command = plan

  variables {
    configuration = merge(jsondecode(file("tests/words.json")), {
      kubernetes = {
        engine      = "managed", cloud = "gcp", namespace = "app", pod_cidr = "10.42.0.0/16", service_cidr = "10.43.0.0/16"
        node_access = { permissions = [], secrets = [] }
        managed = {
          version    = "1.34"
          node_pools = { workers = { size = "large", count = 2, disk = { size_gb = 40, type = "ssd" } } }
        }
      }
    })
  }

  assert {
    condition     = length([for key in keys(output.instances) : key if startswith(key, "k3s-")]) == 0
    error_message = "A managed cluster must not create K3s VMs."
  }
  assert {
    condition = (
      output.managed_cluster.node_pools["workers"].machine_type == "e2-standard-4" &&
      output.managed_cluster.node_pools["workers"].disk.type == "pd-ssd" &&
      output.managed_cluster.node_pools["workers"].disk.size_gb == 40
    )
    error_message = "Pool size and disk words must become the cluster cloud's values."
  }
  assert {
    condition     = contains(output.bastion_clouds, "gcp") && length(output.gcp_bastion) == 1
    error_message = "The cloud of the managed cluster gets a bastion (its API is private)."
  }
}
