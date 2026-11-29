locals {
  backup_start_minutes = tonumber(split(":", var.cfg.managed_sql.backup_start_time)[0]) * 60 + tonumber(split(":", var.cfg.managed_sql.backup_start_time)[1])
  backup_end_minutes   = (local.backup_start_minutes + 30) % 1440
  backup_window        = "${var.cfg.managed_sql.backup_start_time}-${format("%02d:%02d", floor(local.backup_end_minutes / 60), local.backup_end_minutes % 60)}"
}

resource "aws_db_instance" "main" {
  identifier     = local.instance_name
  engine         = "postgres"
  engine_version = var.cfg.managed_sql.version
  instance_class = local.mappings.sql_sizes[var.cfg.managed_sql.size]

  storage_type          = local.mappings.sql_disk_types[var.cfg.managed_sql.disk_type]
  allocated_storage     = max(20, var.cfg.managed_sql.disk_size_gb)
  max_allocated_storage = var.cfg.managed_sql.max_disk_size_gb
  storage_encrypted     = true

  availability_zone      = var.cfg.managed_sql.high_availability ? null : local.zone
  multi_az               = var.cfg.managed_sql.high_availability
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.database.id]
  publicly_accessible    = false

  db_name             = var.cfg.database.name
  username            = var.cfg.database.migration_user
  password_wo         = ephemeral.aws_secretsmanager_secret_version.migration.secret_string
  password_wo_version = lookup(var.revisions, local.migration_password, 1)

  backup_retention_period    = var.cfg.managed_sql.backup_retention_days
  backup_window              = local.backup_window
  auto_minor_version_upgrade = true
  deletion_protection        = var.cfg.managed_sql.deletion_protection
  skip_final_snapshot        = !var.cfg.managed_sql.aws.final_snapshot
  final_snapshot_identifier  = var.cfg.managed_sql.aws.final_snapshot ? "${local.instance_name}-final" : null
  apply_immediately          = true
}
