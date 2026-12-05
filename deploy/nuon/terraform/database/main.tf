# Umami's database: one PostgreSQL 16 server on RDS in the install's private subnets, reachable only from what
# carries the "database clients" security group (the Umami service). Its password is the one Nuon's setup stack
# generated into the customer's Secrets Manager; Terraform reads it as an ephemeral value and hands it to RDS through
# a write-only argument, so it is never in Terraform's state, plan or Nuon's outputs. Umami reads one connection
# string, DATABASE_URL, which this module writes into its own secret the same way.

locals {
  name = "umami-${var.install_id}"
}

data "aws_subnets" "private" {
  filter {
    name   = "vpc-id"
    values = [var.vpc_id]
  }

  tags = {
    "install.nuon.co/id"     = var.install_id
    "network.nuon.co/domain" = "internal"
  }
}

# What may open a connection to the database: the service attaches this group; it has no rules of its own.
resource "aws_security_group" "db_clients" {
  name        = "${local.name}-db-clients"
  description = "Umami: may connect to the database"
  vpc_id      = var.vpc_id
}

resource "aws_security_group" "db" {
  name        = "${local.name}-db"
  description = "Umami: the database, open only to its clients"
  vpc_id      = var.vpc_id

  ingress {
    description     = "PostgreSQL from Umami"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.db_clients.id]
  }
}

resource "aws_db_subnet_group" "umami" {
  name       = local.name
  subnet_ids = data.aws_subnets.private.ids
}

# Umami's database clients (Prisma's migration engine and node-postgres) don't share one way to trust RDS's
# certificate authority, so the connection stays plain inside the private subnets, open only to the service's
# security group. rds.force_ssl is off for that reason; turning TLS on is a follow-up (TOFU.md).
resource "aws_db_parameter_group" "umami" {
  name   = local.name
  family = "postgres16"

  parameter {
    name  = "rds.force_ssl"
    value = "0"
  }
}

ephemeral "aws_secretsmanager_secret_version" "db_password" {
  secret_id = var.db_password_secret_arn
}

resource "aws_db_instance" "umami" {
  identifier     = local.name
  engine         = "postgres"
  engine_version = "16"
  instance_class = var.db_instance_class

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_name             = "umami"
  username            = "umami"
  password_wo         = ephemeral.aws_secretsmanager_secret_version.db_password.secret_string
  password_wo_version = 1

  db_subnet_group_name   = aws_db_subnet_group.umami.name
  vpc_security_group_ids = [aws_security_group.db.id]
  parameter_group_name   = aws_db_parameter_group.umami.name
  publicly_accessible    = false
  multi_az               = false

  backup_retention_period    = tonumber(var.backup_retention_days)
  auto_minor_version_upgrade = true
  apply_immediately          = true
  copy_tags_to_snapshot      = true

  # Removing the install removes the database with it. A customer who wants a last snapshot takes one first.
  deletion_protection      = false
  skip_final_snapshot      = true
  delete_automated_backups = true
}

resource "aws_secretsmanager_secret" "database_url" {
  name                    = "${var.install_id}/umami-database-url"
  description             = "The Umami database connection string. Made by the install; the Umami service reads it at start."
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "database_url" {
  secret_id                = aws_secretsmanager_secret.database_url.id
  secret_string_wo         = "postgresql://umami:${urlencode(ephemeral.aws_secretsmanager_secret_version.db_password.secret_string)}@${aws_db_instance.umami.address}:${aws_db_instance.umami.port}/umami?sslmode=disable"
  secret_string_wo_version = 1
}
