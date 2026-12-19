# Cloud SQL with a private IP only: reachable from the VPC through Private Service Access

locals {
  peering = split("/", var.settings.peering_cidr)
}

locals {
  database_url = "postgres://${google_sql_user.app.name}:${random_password.user.result}@${google_sql_database_instance.db.private_ip_address}:5432/${google_sql_database.app.name}?sslmode=require"
}

# The range is set explicitly so GCP does not pick one that overlaps the k3s pod/service CIDRs
resource "google_compute_global_address" "services" {
  name          = "${var.name}-db-peering"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  address       = local.peering[0]
  prefix_length = tonumber(local.peering[1])
  network       = var.network_id
}

resource "google_service_networking_connection" "services" {
  network                 = var.network_id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.services.name]

  # GCP does not allow deleting the peering right after the database is deleted
  deletion_policy = "ABANDON"
}

# The name of a deleted Cloud SQL instance stays taken for a while, hence the suffix
resource "random_id" "suffix" {
  byte_length = 2
}

resource "random_password" "user" {
  length  = 24
  special = false
}

resource "google_sql_database_instance" "db" {
  name                = "${var.name}-db-${random_id.suffix.hex}"
  database_version    = "POSTGRES_${var.settings.version}"
  region              = var.region
  deletion_protection = var.settings.deletion_protection

  settings {
    tier              = var.settings.tier
    edition           = "ENTERPRISE" # custom tiers are not available in Enterprise Plus
    availability_type = var.settings.ha ? "REGIONAL" : "ZONAL"
    disk_size         = var.settings.disk_size_gb
    disk_type         = "PD_SSD"

    location_preference {
      zone = var.settings.zone
    }

    ip_configuration {
      ipv4_enabled    = false
      private_network = var.network_id
      ssl_mode        = "ENCRYPTED_ONLY"
    }

    # HA requires backups and PITR
    backup_configuration {
      enabled                        = var.settings.backups || var.settings.ha
      point_in_time_recovery_enabled = var.settings.ha
    }
  }

  depends_on = [google_service_networking_connection.services]
}

resource "google_sql_database" "app" {
  name     = var.settings.database
  instance = google_sql_database_instance.db.name
}

resource "google_sql_user" "app" {
  name     = var.settings.user
  instance = google_sql_database_instance.db.name
  password = random_password.user.result

  # PostgreSQL refuses to drop a role that owns tables (osm-history creates them), and Terraform may delete the user before
  # the database. The user goes away with the instance.
  deletion_policy = "ABANDON"
}