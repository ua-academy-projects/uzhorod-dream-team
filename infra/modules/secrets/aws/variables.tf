variable "config" {
  description = "infra/config.json as a whole; this module uses prefix"
  type = object({
    prefix = string
  })
}

variable "secrets" {
  description = "The secrets to make in AWS, by their config.json names (e.g. db-password)"
  type        = list(string)
}

variable "db_password" {
  description = "The value of the secret db-password (modules/secrets makes it); never in the state"
  type        = string
  ephemeral   = true
}

variable "db_password_version" {
  description = "database.password_version: a bigger number writes a new password"
  type        = number
}
