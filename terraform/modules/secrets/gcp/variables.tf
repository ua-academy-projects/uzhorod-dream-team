variable "config" {
  description = "Shared configuration; this module selects its own settings."
  type = object({
    secret_manager = object({
      # The shared datamonitor-env secret and its VM account (kept from the first release).
      secret_id    = optional(string, "datamonitor-env")
      account_id   = optional(string, "datamonitor-vm")
      display_name = optional(string, "Data Monitor VM Service Account")
      roles        = optional(set(string), ["roles/secretmanager.secretAccessor"])
      services = map(object({
        secret_id    = string
        account_id   = string
        display_name = string
      }))
    })
  })
}
