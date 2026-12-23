locals {
  aks_type = "microsoft.containerservice/managedclusters"
  pg_type  = "microsoft.dbforpostgresql/flexibleservers"

  titles = { cpu_percent = "CPU", memory_percent = "RAM", disk_percent = "disk" }

  aks = {
    cpu_percent    = "node_cpu_usage_percentage"
    memory_percent = "node_memory_working_set_percentage"
    disk_percent   = "node_disk_usage_percentage"
  }

  k3s = {
    cpu_percent    = "Perf | where CounterName == '% Processor Time'"
    memory_percent = "Perf | where CounterName == '% Used Memory'"
    disk_percent   = "Perf | where CounterName == '% Used Space' and InstanceName == '/'"
  }

  per_node = "summarize Percent = avg(CounterValue) by bin(TimeGenerated, 1m), Computer"
}

resource "azurerm_virtual_machine_extension" "agent" {
  for_each                   = var.nodes
  name                       = "AzureMonitorLinuxAgent"
  virtual_machine_id         = each.value.vm_id
  publisher                  = "Microsoft.Azure.Monitor"
  type                       = "AzureMonitorLinuxAgent"
  type_handler_version       = "1.21"
  auto_upgrade_minor_version = true
  automatic_upgrade_enabled  = true
  tags                       = local.tags

  settings = jsonencode({
    authentication = { managedIdentity = { "identifier-name" = "mi_res_id", "identifier-value" = each.value.identity_id } }
  })
}

resource "azurerm_monitor_data_collection_rule_association" "node" {
  for_each                = var.nodes
  name                    = "${var.config.prefix}-k3s"
  target_resource_id      = each.value.vm_id
  data_collection_rule_id = azurerm_monitor_data_collection_rule.k3s[0].id
}
