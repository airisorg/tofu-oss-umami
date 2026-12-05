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

variable "zone_id" {
  type        = string
  description = "The install's public Route 53 zone, for Umami's address record."
}

variable "domain_name" {
  type        = string
  description = "Umami's address without the scheme, from the certificate component."
}

variable "certificate_arn" {
  type        = string
  description = "The issued certificate, from the certificate component."
}

variable "allowed_cidrs" {
  type        = string
  default     = "0.0.0.0/0"
  description = "Who may open Umami: IPv4 ranges, separated by commas."

  validation {
    condition     = alltrue([for c in split(",", var.allowed_cidrs) : can(cidrhost(trimspace(c), 0))])
    error_message = "allowed_cidrs must be IPv4 ranges such as 203.0.113.0/24, separated by commas."
  }
}
