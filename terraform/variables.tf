variable "aws_region" {
  description = "AWS Region; use a region that supports the chosen instance type."
  type        = string
  default     = "us-east-1"
}

variable "availability_zone" {
  description = "Availability Zone for the lab subnet; must be in aws_region."
  type        = string
  default     = "us-east-1b"
}

variable "key_name" {
  description = "Existing EC2 SSH key pair name in aws_region (not a PEM filename)."
  type        = string
}

variable "admin_cidr" {
  description = "Your current public IPv4 address as a /32 CIDR, for SSH to the controller only."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) && endswith(var.admin_cidr, "/32")
    error_message = "Use a single public IPv4 address in CIDR notation, e.g. 203.0.113.10/32."
  }
}

variable "instance_type" {
  description = "x86_64 EC2 instance type supported in the selected AZ; check cost before applying."
  type        = string
  default     = "t3.small"
}
