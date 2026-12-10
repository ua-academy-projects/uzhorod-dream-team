variable "name" {
  description = "Name prefix for alarms and the SNS topic."
  type        = string
}
variable "instance_ids" {
  description = "EC2 instance IDs keyed by VM resource key."
  type        = map(string)
}
variable "email" {
  description = "Email address subscribed to alarm notifications."
  type        = string
}
variable "cpu_threshold" {
  description = "CPU utilization percentage that triggers an alarm."
  type        = number
}
