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

variable "zone_id" {
  type        = string
  description = "The install's public Route 53 zone (<install>.nuon.run), which the sandbox makes and Nuon delegates."
}

variable "zone_name" {
  type        = string
  description = "That zone's name, such as inl123.nuon.run."
}
