locals {
  workspace_id  = var.managed ? var.workspace_id : azurerm_log_analytics_workspace.k3s[0].id
  pods_problems = ["CrashLoopBackOff", "ImagePullBackOff", "ErrImagePull", "CreateContainerConfigError"]

  pods = (var.managed
    ? "KubeEvents | where Reason in ('BackOff', 'Failed') | project TimeGenerated, Namespace, Name, Reason, Message"
    : "Syslog | project TimeGenerated, Computer, SyslogMessage"
  )
}

resource "azurerm_log_analytics_workspace" "k3s" {
  count               = var.managed ? 0 : 1
  name                = "${var.config.prefix}-k3s"
  resource_group_name = var.resource_group
  location            = var.location
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = local.tags
}

resource "azurerm_monitor_data_collection_rule" "k3s" {
  count               = var.managed ? 0 : 1
  name                = "${var.config.prefix}-k3s"
  resource_group_name = var.resource_group
  location            = var.location
  kind                = "Linux"
  tags                = local.tags

  destinations {
    log_analytics {
      name                  = "workspace"
      workspace_resource_id = azurerm_log_analytics_workspace.k3s[0].id
    }
  }

  data_sources {
    performance_counter {
      name                          = "node"
      streams                       = ["Microsoft-Perf"]
      sampling_frequency_in_seconds = 60
      counter_specifiers = [
        "Processor(*)\\% Processor Time",
        "Memory(*)\\% Used Memory",
        "Logical Disk(*)\\% Used Space",
      ]
    }

    syslog {
      name           = "k3s"
      streams        = ["Microsoft-Syslog"]
      facility_names = ["daemon"]
      log_levels     = ["*"]
    }
  }

  data_flow {
    streams      = ["Microsoft-Perf"]
    destinations = ["workspace"]
  }

  data_flow {
    streams       = ["Microsoft-Syslog"]
    destinations  = ["workspace"]
    output_stream = "Microsoft-Syslog"
    transform_kql = "source | where ${join(" or ", [for problem in local.pods_problems : "SyslogMessage contains '${problem}'"])}"
  }
}
