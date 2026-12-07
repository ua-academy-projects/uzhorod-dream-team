output "access" {
  value = {
    aws = {
      user       = var.ssh_user
      public_key = aws_key_pair.this.public_key
      key_name   = aws_key_pair.this.key_name
    }
  }
}

output "instance_profiles" {
  value = { for name, p in aws_iam_instance_profile.vm : name => p.name }
}
