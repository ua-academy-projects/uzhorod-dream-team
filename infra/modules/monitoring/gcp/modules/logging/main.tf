resource "google_logging_metric" "metric" {
  for_each = local.metrics

  name             = each.key
  filter           = each.value.filter
  label_extractors = each.value.labels
  value_extractor  = each.value.value_extractor

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = each.value.value_type
    unit        = each.value.unit

    dynamic "labels" {
      for_each = each.value.labels
      content {
        key        = labels.key
        value_type = "STRING"
      }
    }
  }

  dynamic "bucket_options" {
    for_each = each.value.value_type == "DISTRIBUTION" ? [1] : []
    content {
      exponential_buckets {
        num_finite_buckets = 20
        growth_factor      = 2
        scale              = 0.001
      }
    }
  }
}
