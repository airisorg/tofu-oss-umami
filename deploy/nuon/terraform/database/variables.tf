variable "install_id" {
  type        = string
  description = "Nuon's id for this install. Every name this app makes starts with umami-<install_id>."

  validation {
    condition     = can(regex("^[a-z0-9]{1,26}$", var.install_id))
    error_message = "install_id must be 1 to 26 lowercase letters and digits, as Nuon makes them (load balancer names hold 32 characters)."
  }
}

variable "region" {
  type        = string
  description = "The customer's AWS Region, from Nuon's setup stack."
}

variable "vpc_id" {
  type        = string
  description = "The install's VPC, from Nuon's setup stack."
}

variable "db_password_secret_arn" {
  type        = string
  description = "The Secrets Manager secret Nuon's setup stack made for the database password (secrets.toml db_password, generated at install)."
}

variable "db_instance_class" {
  type        = string
  default     = "db.t4g.micro"
  description = "The database server size."

  validation {
    condition     = can(regex("^db\\.[a-z0-9]+\\.[a-z0-9]+$", var.db_instance_class))
    error_message = "db_instance_class must be an RDS instance class, such as db.t4g.micro or db.t4g.small."
  }
}

variable "backup_retention_days" {
  type        = string
  default     = "1"
  description = "How many days of automatic database backups RDS keeps: 0 to 35 (0 turns them off)."

  validation {
    condition     = can(regex("^[0-9]{1,2}$", var.backup_retention_days)) && tonumber(var.backup_retention_days) <= 35
    error_message = "backup_retention_days must be a whole number from 0 to 35."
  }
}
