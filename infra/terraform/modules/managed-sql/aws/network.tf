resource "aws_db_subnet_group" "main" {
  name       = local.instance_name
  subnet_ids = [for name in var.cfg.managed_sql.aws.subnets : var.network.subnet_ids[name]]
}

locals {
  client_vms = var.cfg.modes.postgres_only ? ["history", "fetcher"] : ["history"]
}

resource "aws_security_group" "database" {
  name        = local.instance_name
  description = "PostgreSQL access from the client VMs"
  vpc_id      = var.network.network_id

  tags = {
    Name = local.instance_name
  }
}

resource "aws_vpc_security_group_ingress_rule" "client" {
  for_each = toset(local.client_vms)

  security_group_id = aws_security_group.database.id
  cidr_ipv4         = "${var.cfg.vm.instances[each.key].private_ip}/32"
  ip_protocol       = "tcp"
  from_port         = 5432
  to_port           = 5432
}
