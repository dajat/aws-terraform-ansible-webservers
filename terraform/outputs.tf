output "controller_public_ip" {
  description = "Elastic IP for administrator SSH."
  value       = aws_eip.controller.public_ip
}

output "web_private_ips" {
  description = "Managed web servers, keyed by inventory name."
  value       = { for name, instance in aws_instance.web : name => instance.private_ip }
}

output "ansible_inventory" {
  description = "INI inventory (generate locally; do not commit live addresses)."
  value       = join("\n", concat(["[webservers]"], [for name, instance in aws_instance.web : "${name} ansible_host=${instance.private_ip}"], ["", "[webservers:vars]", "ansible_user=ec2-user", ""]))
}
