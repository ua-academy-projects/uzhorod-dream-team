output "url" {
  value = "${var.config.project.region}-docker.pkg.dev/${var.config.project.id}/${local.repository}"
}

output "repository_id" {
  value = google_artifact_registry_repository.images.repository_id
}

output "format" {
  value = google_artifact_registry_repository.images.format
}

output "location" {
  value = google_artifact_registry_repository.images.location
}

output "keep_count" {
  value = local.keep
}

output "reader_keys" {
  value = toset(keys(google_artifact_registry_repository_iam_member.reader))
}

output "writer_members" {
  value = toset([google_artifact_registry_repository_iam_member.writer.member])
}

output "all_members" {
  value = toset(concat([for m in google_artifact_registry_repository_iam_member.reader : m.member], [google_artifact_registry_repository_iam_member.writer.member]))
}

output "immutable_tags" {
  value = one(google_artifact_registry_repository.images.docker_config).immutable_tags
}
