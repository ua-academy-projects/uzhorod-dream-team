locals {
  namespace = var.managed ? "ContainerInsights" : var.config.prefix

  metrics = var.managed ? {
    cpu_percent    = "node_cpu_utilization"
    memory_percent = "node_memory_utilization"
    disk_percent   = "node_filesystem_utilization"
    } : {
    cpu_percent    = "cpu_usage_active"
    memory_percent = "mem_used_percent"
    disk_percent   = "disk_used_percent"
  }

  titles = { cpu_percent = "CPU", memory_percent = "RAM", disk_percent = "disk" }
}
