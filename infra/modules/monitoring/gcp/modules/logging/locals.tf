locals {
  positions_re = "msg=.?position (published|stored)"
  errors_re    = "level=ERROR| (ERROR|FATAL|PANIC):|[[](error|crit|alert|emerg)]"

  pods      = "resource.type=\"k8s_container\" resource.labels.cluster_name=\"${var.cluster_name}\" resource.labels.namespace_name=\"iss\""
  container = "EXTRACT(resource.labels.container_name)"
  class     = "REGEXP_EXTRACT(jsonPayload.status, \"^([0-9])[0-9][0-9]$\")"

  metrics = {
    iss_nginx_requests = {
      filter     = "${local.pods} resource.labels.container_name=\"ui\" jsonPayload.status:*"
      value_type = "INT64"
      unit       = "1"
      labels = {
        status          = "EXTRACT(jsonPayload.status)"
        upstream_status = "EXTRACT(jsonPayload.upstream_status)"
        class           = local.class
      }
      value_extractor = null
    }
    iss_nginx_request_time = {
      filter     = "${local.pods} resource.labels.container_name=\"ui\" jsonPayload.status:*"
      value_type = "DISTRIBUTION"
      unit       = "s"
      labels = {
        class = local.class
      }
      value_extractor = "EXTRACT(jsonPayload.request_time)"
    }
    iss_positions = {
      filter     = "${local.pods} textPayload=~\"${local.positions_re}\""
      value_type = "INT64"
      unit       = "1"
      labels = {
        event     = "REGEXP_EXTRACT(textPayload, \"position (published|stored)\")"
        container = local.container
      }
      value_extractor = null
    }
    iss_container_errors = {
      filter     = "${local.pods} textPayload=~\"${local.errors_re}\""
      value_type = "INT64"
      unit       = "1"
      labels = {
        container = local.container
      }
      value_extractor = null
    }
  }
}
