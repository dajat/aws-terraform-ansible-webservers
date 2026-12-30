# AWS Terraform + Ansible Web Server Automation

**AWS · Terraform · Ansible · Amazon Linux 2023 · NGINX**

This project provisions three EC2 web servers with Terraform and configures NGINX on them with one Ansible playbook. The updated source makes the server configuration repeatable and avoids hardcoded AMI, subnet, region, and security group values.

## Scope and architecture

Terraform manages the three web server EC2 instances. The following remain prerequisites managed outside this Terraform configuration:

- An existing VPC and subnet.
- An existing EC2 key pair.
- A security group for the web servers.
- An Ansible controller that can reach the web servers over their private IP addresses.
- A suitable route to the package repositories. The original lab used an S3 gateway endpoint to resolve package download timeouts for private instances.

The original lab also configured the controller, VPC routing, Elastic IPs, and S3 gateway endpoint manually. Those resources are not created by this repository.

The default configuration does not assign public IPv4 addresses to the web servers. Allow SSH from the Ansible controller security group rather than opening port 22 to the internet. Add HTTP access only from the clients that need to reach NGINX.

## Prerequisites

- Terraform 1.6 or later.
- AWS CLI credentials configured through an AWS profile, environment, or IAM role. Do not commit access keys.
- An existing subnet, EC2 key pair, and security group in the selected region.
- Python 3 and Ansible on the controller or management host.
- SSH access from the controller to the web servers.
- The AWS CLI/identity used by Terraform must be able to read the public Amazon Linux AMI SSM parameter.

## 1. Configure Terraform

From the repository root:

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars` with your own region, subnet, key pair, and security group IDs. The example file contains placeholders only.

The configuration resolves the current Amazon Linux 2023 x86_64 AMI through the public AWS Systems Manager parameter:

`/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64`

It creates the three servers with `for_each`, requires IMDSv2, encrypts the root volume, and defaults to private-only instances.

## 2. Validate and provision

Run these commands from the `terraform/` directory:

```bash
terraform init
terraform fmt -check
terraform validate
terraform plan
terraform apply
```

Review the plan before applying it. Terraform creates EC2 instances and may incur AWS charges. When finished with the lab, run `terraform destroy` after confirming that the resources are no longer needed.

The generated `.terraform.lock.hcl` should be committed after the first successful `terraform init` so the provider package checksums are pinned alongside the exact provider version constraint.

## 3. Generate the Ansible inventory

From the repository root:

```bash
bash scripts/generate-inventory.sh
```

The script reads the `webserver_private_ips` Terraform output and writes `ansible/inventory.ini`. That generated inventory is ignored by Git. You can override the SSH user:

```bash
ANSIBLE_USER=ec2-user bash scripts/generate-inventory.sh
```

The script requires Terraform outputs to exist and Python 3 to be installed.

## 4. Configure the web servers

Use the SSH agent or your approved key-forwarding method so the controller can authenticate without copying a private key onto the EC2 instances.

From the repository root, run:

```bash
ansible webservers -m ping
ansible-playbook ansible/playbook.yml
```

The playbook refreshes DNF metadata, installs NGINX, and ensures the service is enabled and running after reboot.

For an additional validation, run the playbook a second time. Once the hosts are configured, the second run should report no configuration changes. This idempotency check is a recommended next validation; it has not been recorded as a result in the historical lab evidence.

## 5. CI validation

The GitHub Actions workflow checks Terraform formatting and validation and runs Ansible Lint. It does not create AWS resources or run `terraform apply`.

## Repository layout

| Path | Purpose |
| --- | --- |
| `terraform/main.tf` | Reusable EC2 resource and current Amazon Linux 2023 AMI lookup |
| `terraform/provider.tf` | Terraform and AWS provider version constraints |
| `terraform/variables.tf` | Region, subnet, key pair, security group, and instance inputs |
| `terraform/outputs.tf` | Instance details and private IPs for Ansible |
| `terraform/terraform.tfvars.example` | Safe configuration template |
| `scripts/generate-inventory.sh` | Builds inventory from Terraform outputs |
| `ansible/playbook.yml` | Idempotent NGINX installation and service configuration |
| `ansible/inventory.ini.example` | Illustrative static inventory format |
| `docs/evidence/` | Screenshots from the original lab |

## Original lab evidence and limitations

The original lab demonstrated three EC2 instances, Ansible connectivity, NGINX installation, and troubleshooting of routing, SSH agent forwarding, DNF, and package downloads. The recorded play recaps showed four successful tasks, two changed, zero unreachable, and zero failed for each server. NGINX was independently checked with `systemctl` on WebServer1.

Those screenshots and results are historical evidence from the original environment. They are not evidence that the updated Terraform configuration has been applied or that the new inventory script and CI workflow have passed in a live AWS environment.

The current Terraform configuration still expects the VPC, subnet, security group, key pair, controller, and routing prerequisites to exist. It is an infrastructure provisioning refactor, not a complete VPC-to-application deployment.
