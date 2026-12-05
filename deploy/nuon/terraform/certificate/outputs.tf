output "arn" {
  value       = aws_acm_certificate_validation.umami.certificate_arn
  description = "The issued certificate, for the load balancer's HTTPS listener."
}

output "domain_name" {
  value       = local.domain_name
  description = "Umami's address without the scheme, such as umami.inl123.nuon.run."
}
