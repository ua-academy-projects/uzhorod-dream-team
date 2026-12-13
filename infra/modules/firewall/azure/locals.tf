locals {
  flow_rules = { for index, flow in var.flows : flow.name => merge(flow, { priority = 200 + index * 10 }) }
}
