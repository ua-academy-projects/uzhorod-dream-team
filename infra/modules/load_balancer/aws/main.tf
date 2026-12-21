locals {
  name = "${var.config.prefix}-k3s-api"
  tags = { app = var.config.prefix, managed-by = "terraform" }
}

resource "aws_lb" "api" {
  name               = local.name
  internal           = true
  load_balancer_type = "network"
  tags               = local.tags

  subnet_mapping {
    subnet_id            = var.subnet_id
    private_ipv4_address = cidrhost(var.subnet_cidr, var.api_nlb_ip_index)
  }
}

resource "aws_lb_target_group" "api" {
  name               = local.name
  port               = 6443
  protocol           = "TCP"
  vpc_id             = var.network_id
  preserve_client_ip = "false"
  tags               = local.tags

  health_check {
    protocol = "TCP"
  }
}

resource "aws_lb_target_group_attachment" "control_plane" {
  for_each         = var.control_plane
  target_group_arn = aws_lb_target_group.api.arn
  target_id        = each.value
  port             = 6443
}

resource "aws_lb_listener" "api" {
  load_balancer_arn = aws_lb.api.arn
  port              = 6443
  protocol          = "TCP"
  tags              = local.tags

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.api.arn
  }
}
