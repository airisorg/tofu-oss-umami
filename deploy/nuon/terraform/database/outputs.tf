output "database_url_secret_arn" {
  value       = aws_secretsmanager_secret.database_url.arn
  description = "The secret holding Umami's DATABASE_URL (its value is never an output)."
}

output "db_clients_security_group_id" {
  value       = aws_security_group.db_clients.id
  description = "The security group a service attaches to reach the database."
}

output "endpoint" {
  value       = aws_db_instance.umami.address
  description = "The database server's private address."
}
