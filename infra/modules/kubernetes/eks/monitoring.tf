locals {
  log_groups = var.monitoring ? toset(["application", "performance"]) : toset([])
  iss_logs   = <<-CONF
    [INPUT]
      Name                tail
      Tag                 application.*
      Path                /var/log/containers/*_iss_*.log
      multiline.parser    docker, cri
      DB                  /var/fluent-bit/state/flb_container.db
      Mem_Buf_Limit       50MB
      Skip_Long_Lines     On
      Refresh_Interval    10
      Rotate_Wait         30
      storage.type        filesystem
      Read_from_Head      $${READ_FROM_HEAD}

    [FILTER]
      Name                kubernetes
      Match               application.*
      Kube_URL            https://kubernetes.default.svc:443
      Kube_Tag_Prefix     application.var.log.containers.
      Merge_Log           On
      Merge_Log_Key       log_processed
      K8S-Logging.Parser  On
      K8S-Logging.Exclude Off
      Labels              Off
      Annotations         Off
      Use_Kubelet         On
      Kubelet_Port        10250
      Buffer_Size         0

    [OUTPUT]
      Name                cloudwatch_logs
      Match               application.*
      region              $${AWS_REGION}
      log_group_name      /aws/containerinsights/$${CLUSTER_NAME}/application
      log_stream_prefix   $${HOST_NAME}-
      auto_create_group   false
      extra_user_agent    container-insights
  CONF

  monitoring_configuration = jsonencode({
    agent = {
      config = {
        logs = {
          metrics_collected = {
            kubernetes = {
              enhanced_container_insights = true
              accelerated_compute_metrics = false
            }
          }
        }
      }
    }
    manager = {
      applicationSignals = {
        autoMonitor = {
          monitorAllServices = false
        }
      }
    }
    containerLogs = {
      fluentBit = {
        config = {
          extraFiles = {
            "application-log.conf" = local.iss_logs
            "dataplane-log.conf"   = ""
            "host-log.conf"        = ""
          }
        }
      }
    }
  })
}

resource "aws_cloudwatch_log_group" "insights" {
  for_each = local.log_groups

  name              = "/aws/containerinsights/${var.name}/${each.key}"
  retention_in_days = 30
  tags              = local.tags
}

resource "aws_eks_addon" "monitoring" {
  count = var.monitoring ? 1 : 0

  cluster_name                = aws_eks_cluster.eks.name
  addon_name                  = "amazon-cloudwatch-observability"
  configuration_values        = local.monitoring_configuration
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
  tags                        = local.tags

  depends_on = [aws_eks_node_group.nodes, aws_eks_addon.coredns, aws_cloudwatch_log_group.insights]
}
