data "aws_ssm_parameter" "amazon_linux_2023_ami" {
  name = var.ami_ssm_parameter
}

resource "aws_instance" "webservers" {
  for_each = var.webserver_names

  ami                         = data.aws_ssm_parameter.amazon_linux_2023_ami.value
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  key_name                    = var.key_name
  vpc_security_group_ids      = var.security_group_ids
  associate_public_ip_address = var.associate_public_ip_address

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
    volume_size = 8
  }

  tags = {
    Name      = each.key
    Project   = "aws-terraform-ansible-webservers"
    ManagedBy = "Terraform"
  }
}
