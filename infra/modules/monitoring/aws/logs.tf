locals {
  pods_log      = var.managed ? "/aws/containerinsights/${var.config.prefix}/dataplane" : aws_cloudwatch_log_group.k3s[0].name
  pods_problems = ["CrashLoopBackOff", "ImagePullBackOff", "ErrImagePull", "CreateContainerConfigError"]
}

resource "aws_cloudwatch_log_group" "k3s" {
  count             = var.managed ? 0 : 1
  name              = "/${var.config.prefix}/k3s"
  retention_in_days = 7
  tags              = local.tags
}

resource "aws_cloudwatch_log_metric_filter" "pods" {
  name           = "${var.config.prefix}-pods-not-running"
  log_group_name = local.pods_log
  pattern        = join(" ", [for problem in local.pods_problems : "?${problem}"])

  metric_transformation {
    name      = "pods_not_running"
    namespace = var.config.prefix
    value     = "1"
  }
}
