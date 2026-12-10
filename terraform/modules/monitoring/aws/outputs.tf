output "topic_arn" {
  description = "SNS topic ARN that receives CloudWatch alarm notifications."
  value       = aws_sns_topic.alerts.arn
}
