resource "aws_ecr_repository" "image" {
  for_each = var.images

  name                 = "${var.cfg.name_prefix}/${each.value}"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }
}
