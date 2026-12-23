output "gcp" {
  value = one(module.gcp)
}

output "azure" {
  value = one(module.azure)
}

output "aws" {
  value = one(module.aws)
}

output "dashboard_url" {
  value = {
    gcp   = one(module.gcp[*].dashboard_url)
    azure = one(module.azure[*].dashboard_url)
    aws   = one(module.aws[*].dashboard_url)
  }
}
