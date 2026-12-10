# Offline tests of the resolver: no providers, no credentials.
# Run: terraform -chdir=terraform/modules/vm-config init && terraform -chdir=terraform/modules/vm-config test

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
