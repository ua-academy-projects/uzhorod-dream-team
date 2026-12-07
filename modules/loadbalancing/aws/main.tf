# Two network load balancers (TCP passthrough), as in GCP:
#   api:     internal, in the private subnets, in front of the k8s API of the control planes
#   ingress: internet-facing, in the public subnets, in front of Traefik on the workers (TLS stays in the cluster)
# Targets are instances. The api balancer does not keep the client address: with it a control plane could not reach the API
# through the balancer (hairpin). The ingress balancer keeps it, so the client address reaches Traefik.

locals {
  # "<vm>/<port>" => { vm, port }
  api_targets = {
    for pair in setproduct([for n, s in var.servers : n if s.role == var.internal.role], var.internal.ports) :
    "${pair[0]}/${pair[1]}" => { vm = pair[0], port = pair[1] }
  }
  ingress_targets = {
    for pair in setproduct([for n, s in var.servers : n if s.role == var.external.role], var.external.ports) :
    "${pair[0]}/${pair[1]}" => { vm = pair[0], port = pair[1] }
  }
}

resource "aws_lb" "api" {
  name                             = "${var.name}-api"
  internal                         = true
  load_balancer_type               = "network"
  subnets                          = values(var.subnet_ids["private"])
  enable_cross_zone_load_balancing = true
}

resource "aws_lb_target_group" "api" {
  for_each = toset(var.internal.ports)

  name               = "${var.name}-api-${each.key}"
  port               = tonumber(each.key)
  protocol           = "TCP"
  vpc_id             = var.vpc_id
  target_type        = "instance"
  preserve_client_ip = false

  health_check {
    protocol            = "TCP"
    port                = tostring(var.internal.health_check_port)
    interval            = 10
    healthy_threshold   = 3
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "api" {
  for_each = toset(var.internal.ports)

  load_balancer_arn = aws_lb.api.arn
  port              = tonumber(each.key)
  protocol          = "TCP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.api[each.key].arn
  }
}

resource "aws_lb_target_group_attachment" "api" {
  for_each = local.api_targets

  target_group_arn = aws_lb_target_group.api[each.value.port].arn
  target_id        = var.servers[each.value.vm].self_link
  port             = tonumber(each.value.port)
}

resource "aws_lb" "ingress" {
  name                             = "${var.name}-ingress"
  internal                         = false
  load_balancer_type               = "network"
  subnets                          = values(var.subnet_ids["public"])
  enable_cross_zone_load_balancing = true
}

resource "aws_lb_target_group" "ingress" {
  for_each = toset(var.external.ports)

  name               = "${var.name}-ingress-${each.key}"
  port               = tonumber(each.key)
  protocol           = "TCP"
  vpc_id             = var.vpc_id
  target_type        = "instance"
  preserve_client_ip = true

  health_check {
    protocol            = "TCP"
    port                = tostring(var.external.health_check_port)
    interval            = 10
    healthy_threshold   = 3
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "ingress" {
  for_each = toset(var.external.ports)

  load_balancer_arn = aws_lb.ingress.arn
  port              = tonumber(each.key)
  protocol          = "TCP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.ingress[each.key].arn
  }
}

resource "aws_lb_target_group_attachment" "ingress" {
  for_each = local.ingress_targets

  target_group_arn = aws_lb_target_group.ingress[each.value.port].arn
  target_id        = var.servers[each.value.vm].self_link
  port             = tonumber(each.value.port)
}
