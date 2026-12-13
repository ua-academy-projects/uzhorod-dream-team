output "profiles" {
  description = "IAM instance profile names keyed by service."
  value       = { for k, v in aws_iam_instance_profile.service : k => v.name }
}
