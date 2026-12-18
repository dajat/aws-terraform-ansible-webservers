resource "aws_instance" "web1" {
  ami           = "ami-0b371e9137cb26847" # Amazon Linux 2023 AMI used in the original lab
  instance_type = "t3.small"
  subnet_id     = "REPLACE_WITH_YOUR_SUBNET_ID"
  key_name      = var.key_name
  tags = {
    Name = "WebServer1"
  }
}

resource "aws_instance" "web2" {
  ami           = "ami-0b371e9137cb26847"
  instance_type = "t3.small"
  subnet_id     = "REPLACE_WITH_YOUR_SUBNET_ID"
  key_name      = var.key_name
  tags = {
    Name = "WebServer2"
  }
}

resource "aws_instance" "web3" {
  ami           = "ami-0b371e9137cb26847"
  instance_type = "t3.small"
  subnet_id     = "REPLACE_WITH_YOUR_SUBNET_ID"
  key_name      = var.key_name
  tags = {
    Name = "WebServer3"
  }
}
