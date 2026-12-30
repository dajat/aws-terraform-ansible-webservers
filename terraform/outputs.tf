output "webserver_private_ips" {
  description = "Private IP addresses keyed by the Terraform web server names."
  value = {
    for name, server in aws_instance.webservers : name => server.private_ip
  }
}

output "webserver_instances" {
  description = "EC2 instance IDs and network addresses keyed by web server name."
  value = {
    for name, server in aws_instance.webservers : name => {
      instance_id = server.id
      private_ip  = server.private_ip
      public_ip   = server.public_ip
    }
  }
}
