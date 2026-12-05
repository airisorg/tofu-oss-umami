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

variable "image_repository" {
  type        = string
  description = "Umami's image in the install's own ECR repository, where Nuon copied it (component img_umami)."
}

variable "image_tag" {
  type        = string
  description = "That image's tag."
}

variable "target_group_arn" {
  type        = string
  description = "The load balancer's target group, from the alb component."
}

variable "alb_security_group_id" {
  type        = string
  description = "The load balancer's security group, from the alb component."
}

variable "db_clients_security_group_id" {
  type        = string
  description = "The group that may reach the database, from the database component."
}

variable "database_url_secret_arn" {
  type        = string
  description = "The secret holding DATABASE_URL, from the database component."
}

variable "app_secret_arn" {
  type        = string
  description = "The secret Nuon's setup stack generated for APP_SECRET (secrets.toml app_secret)."
}

variable "admin_password_arn" {
  type        = string
  description = "The secret Nuon's setup stack generated for the admin password (secrets.toml admin_password)."
}

variable "cpu" {
  type        = string
  default     = "512"
  description = "The task's CPU units: 512 is half a vCPU."
}

variable "memory" {
  type        = string
  default     = "1024"
  description = "The task's memory in MiB."
}
