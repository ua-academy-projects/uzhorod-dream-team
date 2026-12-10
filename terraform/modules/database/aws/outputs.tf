output "address" {
  description = "RDS endpoint hostname."
  value       = aws_db_instance.main.address
}
output "master_secret_arn" {
  description = "ARN of the RDS-managed Secrets Manager secret with the master password."
  value       = aws_db_instance.main.master_user_secret[0].secret_arn
}
