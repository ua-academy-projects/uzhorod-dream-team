output "aws_profiles" {
  description = "AWS: instance profile name per service, or empty."
  value       = try(module.aws[0].profiles, {})
}


