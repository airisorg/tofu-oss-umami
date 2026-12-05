output "cluster_name" {
  value       = aws_ecs_cluster.umami.name
  description = "The ECS cluster Umami runs in."
}

output "service_name" {
  value       = aws_ecs_service.umami.name
  description = "Umami's ECS service."
}

output "log_group" {
  value       = aws_cloudwatch_log_group.umami.name
  description = "Where Umami's logs are."
}
