resource "aws_db_instance" "main" {
  identifier     = local.instance_name
  engine         = "postgres"
  engine_version = "16"
  instance_class = local.mappings.sql_sizes[var.cfg.managed_sql.size]

  storage_type          = "gp3"
  allocated_storage     = max(20, var.cfg.managed_sql.disk_size_gb)
  max_allocated_storage = 100
  storage_encrypted     = true

  availability_zone      = local.zone
  multi_az               = false
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.database.id]
  publicly_accessible    = false

  db_name             = var.cfg.database.name
  username            = "kyiv_air_migrate"
  password_wo         = ephemeral.aws_secretsmanager_secret_version.migration.secret_string
  password_wo_version = lookup(var.revisions, local.migration_password, 1)

  backup_retention_period    = var.cfg.managed_sql.backup_retention_days
  backup_window              = "03:00-03:30"
  auto_minor_version_upgrade = true
  deletion_protection        = var.cfg.managed_sql.deletion_protection
  skip_final_snapshot        = true
  apply_immediately          = true
}
