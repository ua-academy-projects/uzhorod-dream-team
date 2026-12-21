locals {
  node = var.managed ? "resource.label.node_name" : "resource.label.instance_id"

  gke = {
    cpu_percent = {
      title       = "CPU"
      filter      = "resource.type=\"k8s_node\" AND metric.type=\"kubernetes.io/node/cpu/allocatable_utilization\""
      denominator = null
      scale       = 0.01
    }
    memory_percent = {
      title       = "RAM"
      filter      = "resource.type=\"k8s_node\" AND metric.type=\"kubernetes.io/node/memory/allocatable_utilization\" AND metric.label.memory_type=\"non-evictable\""
      denominator = null
      scale       = 0.01
    }
    disk_percent = {
      title       = "disk"
      filter      = "resource.type=\"k8s_node\" AND metric.type=\"kubernetes.io/node/ephemeral_storage/used_bytes\""
      denominator = "resource.type=\"k8s_node\" AND metric.type=\"kubernetes.io/node/ephemeral_storage/total_bytes\""
      scale       = 0.01
    }
  }

  k3s = {
    cpu_percent = {
      title       = "CPU"
      filter      = "resource.type=\"gce_instance\" AND metric.type=\"agent.googleapis.com/cpu/utilization\" AND metric.label.cpu_state!=\"idle\""
      denominator = null
      scale       = 1
    }
    memory_percent = {
      title       = "RAM"
      filter      = "resource.type=\"gce_instance\" AND metric.type=\"agent.googleapis.com/memory/percent_used\" AND metric.label.state=\"used\""
      denominator = null
      scale       = 1
    }
    disk_percent = {
      title       = "disk"
      filter      = "resource.type=\"gce_instance\" AND metric.type=\"agent.googleapis.com/disk/percent_used\" AND metric.label.state=\"used\" AND metric.label.device=\"/dev/sda1\""
      denominator = null
      scale       = 1
    }
  }

  nodes = var.managed ? local.gke : local.k3s
}
