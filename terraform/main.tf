# Region-specific Amazon Linux 2023 x86_64 AMI.
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_vpc" "lab" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "terraform-ansible-lab" }
}

# Same single-subnet topology as the lab. No automatic public IP assignment.
resource "aws_subnet" "lab" {
  vpc_id                  = aws_vpc.lab.id
  cidr_block              = "10.0.0.0/20"
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = false
  tags                    = { Name = "lab-subnet" }
}

resource "aws_internet_gateway" "lab" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "lab-igw" }
}

resource "aws_route_table" "lab" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "lab-public-route-table" }
}

resource "aws_route" "internet" {
  route_table_id         = aws_route_table.lab.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.lab.id
}

resource "aws_route_table_association" "lab" {
  subnet_id      = aws_subnet.lab.id
  route_table_id = aws_route_table.lab.id
}

# S3 gateway endpoint: package access for EC2 instances without public IPs.
# Default endpoint policy (full access) for the lab; restrict in production.
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.lab.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.lab.id]
  tags              = { Name = "lab-s3-repositories" }
}

resource "aws_security_group" "controller" {
  name_prefix = "ansible-controller-"
  description = "SSH from the administrator only"
  vpc_id      = aws_vpc.lab.id
  tags        = { Name = "ansible-controller" }
}

resource "aws_security_group" "web" {
  name_prefix = "ansible-web-"
  description = "SSH and HTTP from Ansible controller only"
  vpc_id      = aws_vpc.lab.id
  tags        = { Name = "ansible-web" }
}

resource "aws_vpc_security_group_ingress_rule" "controller_ssh" {
  security_group_id = aws_security_group.controller.id
  description       = "SSH from administrator"
  cidr_ipv4         = var.admin_cidr
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
}

resource "aws_vpc_security_group_egress_rule" "controller_https" {
  security_group_id = aws_security_group.controller.id
  description       = "HTTPS package repositories"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_egress_rule" "controller_ssh_web" {
  security_group_id            = aws_security_group.controller.id
  referenced_security_group_id = aws_security_group.web.id
  description                  = "SSH to managed web servers"
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

resource "aws_vpc_security_group_egress_rule" "controller_http_web" {
  security_group_id            = aws_security_group.controller.id
  referenced_security_group_id = aws_security_group.web.id
  description                  = "HTTP validation of managed web servers"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_vpc_security_group_ingress_rule" "web_ssh" {
  security_group_id            = aws_security_group.web.id
  referenced_security_group_id = aws_security_group.controller.id
  description                  = "SSH from controller"
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

resource "aws_vpc_security_group_ingress_rule" "web_http" {
  security_group_id            = aws_security_group.web.id
  referenced_security_group_id = aws_security_group.controller.id
  description                  = "HTTP validation from controller"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_vpc_security_group_egress_rule" "web_s3" {
  security_group_id = aws_security_group.web.id
  description       = "HTTPS to the regional S3 endpoint prefix list"
  prefix_list_id    = aws_vpc_endpoint.s3.prefix_list_id
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_instance" "controller" {
  ami                         = nonsensitive(data.aws_ssm_parameter.al2023.value)
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.lab.id
  associate_public_ip_address = false
  key_name                    = var.key_name
  vpc_security_group_ids      = [aws_security_group.controller.id]

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    encrypted = true
  }

  tags = { Name = "AnsibleServer" }
}

resource "aws_eip" "controller" {
  domain   = "vpc"
  instance = aws_instance.controller.id

  depends_on = [aws_internet_gateway.lab]
  tags       = { Name = "ansible-controller-eip" }
}

resource "aws_instance" "web" {
  for_each                    = toset(["WebServer1", "WebServer2", "WebServer3"])
  ami                         = nonsensitive(data.aws_ssm_parameter.al2023.value)
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.lab.id
  associate_public_ip_address = false
  key_name                    = var.key_name
  vpc_security_group_ids      = [aws_security_group.web.id]

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    encrypted = true
  }

  tags = { Name = each.key }
}
