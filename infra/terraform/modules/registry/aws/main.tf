locals {
  images = toset(flatten([for images in values(var.vm_images) : tolist(images)]))
}

resource "aws_ecr_repository" "image" {
  for_each = local.images

  name                 = "${var.cfg.name_prefix}/${each.value}"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }
}
