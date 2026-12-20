# RDS PostgreSQL in the private subnets, reachable from the nodes and the bastion (the tailnet) only. RDS forces TLS (rds.force_ssl) for PostgreSQL 15+.
# settings.peering_cidr is GCP only.

locals {
  database_url = "postgres://${aws_db_instance.db.username}:${random_password.user.result}@${aws_db_instance.db.address}:${aws_db_instance.db.port}/${aws_db_instance.db.db_name}?sslmode=require"
}

# The identifier of a deleted instance stays taken while its final snapshot is made, hence the suffix
resource "random_id" "suffix" {
  byte_length = 2
}

resource "random_password" "user" {
  length  = 24
  special = false
}

resource "aws_db_subnet_group" "db" {
  name       = "${var.name}-db"
  subnet_ids = var.subnet_ids
}

resource "aws_security_group" "db" {
  name        = "${var.name}-db"
  description = "${var.name}: database"
  vpc_id      = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "db" {
  for_each = var.client_security_groups

  security_group_id            = aws_security_group.db.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = each.value
}

resource "aws_db_instance" "db" {
  identifier     = "${var.name}-db-${random_id.suffix.hex}"
  engine         = "postgres"
  engine_version = tostring(var.settings.version) # the major version: RDS picks its default minor
  instance_class = var.settings.tier

  # gp3 starts at 20 GB
  allocated_storage = max(var.settings.disk_size_gb, 20)
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = var.settings.database
  username = var.settings.user
  password = random_password.user.result

  db_subnet_group_name   = aws_db_subnet_group.db.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false

  multi_az          = var.settings.ha
  availability_zone = var.settings.ha ? null : var.settings.zone

  # HA wants backups, as in GCP
  backup_retention_period = var.settings.backups || var.settings.ha ? 7 : 0

  deletion_protection       = var.settings.deletion_protection
  skip_final_snapshot       = !var.settings.deletion_protection
  final_snapshot_identifier = var.settings.deletion_protection ? "${var.name}-db-${random_id.suffix.hex}-final" : null

  auto_minor_version_upgrade = true
  apply_immediately          = true
}
