variable "aws_region" {
  description = "AWS region where the existing subnet and web servers are located."
  type        = string
  default     = "us-east-1"
}

variable "subnet_id" {
  description = "Existing private subnet ID for the web servers."
  type        = string

  validation {
    condition     = can(regex("^subnet-", var.subnet_id))
    error_message = "subnet_id must be an AWS subnet ID beginning with subnet-."
  }
}

variable "key_name" {
  description = "Name of the existing EC2 key pair used for SSH access."
  type        = string

  validation {
    condition     = length(trimspace(var.key_name)) > 0
    error_message = "key_name must not be empty."
  }
}

variable "security_group_ids" {
  description = "Existing security group IDs attached to each web server. Restrict SSH to the Ansible controller."
  type        = list(string)

  validation {
    condition     = length(var.security_group_ids) > 0 && alltrue([for id in var.security_group_ids : can(regex("^sg-", id))])
    error_message = "security_group_ids must contain at least one valid security group ID."
  }
}

variable "instance_type" {
  description = "EC2 instance type for each web server."
  type        = string
  default     = "t3.small"
}

variable "ami_ssm_parameter" {
  description = "SSM public parameter that resolves to the current Amazon Linux 2023 x86_64 AMI in the selected region."
  type        = string
  default     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

variable "webserver_names" {
  description = "Names used for the web server EC2 instances and Ansible inventory hosts."
  type        = set(string)
  default     = ["WebServer1", "WebServer2", "WebServer3"]
}

variable "associate_public_ip_address" {
  description = "Whether to assign public IPv4 addresses. Keep false when the Ansible controller reaches the instances over the VPC."
  type        = bool
  default     = false
}
