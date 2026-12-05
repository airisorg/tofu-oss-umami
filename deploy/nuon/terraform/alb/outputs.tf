output "app_url" {
  value       = "https://${var.domain_name}"
  description = "Umami's address. The installer's Open app button opens it (installer.tofu.json)."
}

output "security_group_id" {
  value       = aws_security_group.alb.id
  description = "The load balancer's security group: the service lets in only this."
}

output "target_group_arn" {
  value       = aws_lb_target_group.umami.arn
  description = "Where the service registers its tasks."
}
