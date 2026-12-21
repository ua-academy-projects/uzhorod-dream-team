variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, database (managed, password_version), app.db_name and app.db_user"
  type = object({
    prefix = string
    database = object({
      password_version = number
      managed = object({
        version             = string
        disk_gb             = number
        deletion_protection = bool
      })
    })
    app = object({ db_name = string, db_user = string })
  })
}

variable "network" {
  description = "Where the database lives and who may reach it (modules/network): our VPC, two private subnets in two zones, the VMs' subnet (VMs, EKS nodes and pods)"
  type = object({
    network_id          = string
    database_subnet_ids = list(string)
    subnet_cidr         = string
  })
}

variable "zone" {
  description = "The AWS zone of the VMs, e.g. eu-north-1a: the database stands beside them"
  type        = string
}

variable "size" {
  description = "The RDS instance class, e.g. db.t4g.micro (modules/database turns config.json's word into it)"
  type        = string
}

variable "password" {
  description = "The app user's password, the same as in the secret db-password; never in the state"
  type        = string
  ephemeral   = true
}
