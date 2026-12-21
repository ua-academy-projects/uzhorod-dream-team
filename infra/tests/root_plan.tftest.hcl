# Offline plans of the whole root with mocked providers: no cloud, no credentials.
# One run per cluster engine and cloud, from config.example.json (scripts/test_configs.py writes infra/tests/generated/).
# Run: make test.
mock_provider "google" {}
mock_provider "aws" {
  mock_data "aws_iam_policy_document" { defaults = { json = "{}" } }
  mock_data "aws_caller_identity" { defaults = { account_id = "123456789012" } }
  mock_data "aws_partition" { defaults = { partition = "aws" } }
}
mock_provider "azurerm" {
  mock_resource "azurerm_kubernetes_cluster" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ContainerService/managedClusters/aks" }
  }
  mock_data "azurerm_client_config" { defaults = { tenant_id = "00000000-0000-0000-0000-000000000000", object_id = "00000000-0000-0000-0000-000000000000" } }
}
mock_provider "random" {}

variables {
  monitoring_file           = "../monitoring.json"
  azure_ssh_public_key_file = "tests/generated/operator_key.pub"
}

# Mocked IDs are unknown at plan time, so the monitoring maps keyed by them cannot
# be planned here (a real plan knows them); the module is left out.
override_module {
  target  = module.monitoring
  outputs = { gcp_notification_channel = "projects/p/notificationChannels/1" }
}

run "k3s" {
  command = plan
  variables { config_file = "tests/generated/k3s.json" }
  assert {
    condition     = output.kubernetes_cluster == null && length(module.k3s_node_identity) == 1 && length(module.kubernetes_monitoring) == 0
    error_message = "k3s: no managed cluster, one node identity, no cluster alerts"
  }
}
run "managed_gcp" {
  command = plan
  variables { config_file = "tests/generated/managed-gcp.json" }
  assert {
    condition     = output.kubernetes_cluster.cloud == "gcp"
    error_message = "gke expected"
  }
  assert {
    condition     = length(module.kubernetes_monitoring[0].alert_names) == 5
    error_message = "5 cluster alerts expected (grouped, not per pod)"
  }
}
run "managed_azure" {
  command = plan
  variables { config_file = "tests/generated/managed-azure.json" }
  assert {
    condition     = output.kubernetes_cluster.cloud == "azure"
    error_message = "aks expected"
  }
  assert {
    condition     = length(module.kubernetes_monitoring[0].alert_names) == 4
    error_message = "4 cluster alerts expected (grouped, not per pod)"
  }
}
run "managed_aws" {
  command = plan
  variables { config_file = "tests/generated/managed-aws.json" }
  assert {
    condition     = output.kubernetes_cluster.cloud == "aws"
    error_message = "eks expected"
  }
  assert {
    condition     = length(module.kubernetes_monitoring[0].alert_names) == 8
    error_message = "8 cluster alerts expected (grouped, not per pod)"
  }
}
