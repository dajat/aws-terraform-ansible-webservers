# Reproduce the lab

This is a reconstructed learning implementation, not an import of the original AWS resources. It creates four EC2 instances, an Elastic IP, VPC, subnet, routing, and a regional S3 gateway endpoint. Review the plan and AWS pricing before applying. EC2, EBS, public IPv4 and data transfer may incur fees. Do not assume Free Tier eligibility. The S3 gateway endpoint has no additional endpoint fee.

## 1. Prepare your Mac

Install Terraform and AWS CLI v2 using their official installation instructions. Confirm they are available:

```bash
terraform version
aws --version
aws sts get-caller-identity
```

Configure AWS authentication using an appropriate authorized identity (prefer short-lived credentials or SSO when possible). Confirm you have permissions to create the lab resources. Create or identify an existing EC2 key pair in your selected region and keep the private key on your Mac. Do not paste private key content or credentials into Terraform, screenshots, or Git.

## 2. Configure and provision infrastructure

From the repository root:

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
```

Edit the copied file. Replace the sample key name with the actual EC2 key pair name and the sample CIDR with your current public IPv4 address followed by `/32`. Confirm the instance type is offered in the AZ and that the region and AZ correspond. Then:

```bash
terraform init
terraform fmt -check
terraform validate
terraform plan -out=lab.tfplan
# Review the plan and billing implications before applying:
terraform apply lab.tfplan
terraform output -raw controller_public_ip
terraform output web_private_ips
terraform output -raw ansible_inventory > ../ansible/inventory.ini
```

The generated inventory contains real private IPs and is gitignored. The AMI lookup uses AWS Systems Manager Parameter Store; a future AMI change may cause instance replacement. Inspect future plans carefully.

## 3. Copy the Ansible files and connect

From the Terraform directory, set the following local variables (adjust the key path):

```bash
CONTROLLER_IP="$(terraform output -raw controller_public_ip)"
KEY="$HOME/Downloads/my-key-pair.pem"
chmod 400 "$KEY"
ssh-add "$KEY"
scp -i "$KEY" ../ansible/inventory.ini ../ansible/playbook.yml ../ansible/validate.yml "ec2-user@$CONTROLLER_IP:~/"
ssh -A -i "$KEY" "ec2-user@$CONTROLLER_IP"
```

If the Mac SSH agent is unavailable, start it with `eval "$(ssh-agent -s)"` and load the key again. Verify the controller's host fingerprint against its EC2 system log before accepting the initial SSH prompt. Agent forwarding is suitable only for trusted controllers; do not copy the private key to the controller.

## 4. Prepare the control node

Inside the EC2 controller, not the local macOS shell:

```bash
cat /etc/os-release
sudo dnf install ansible-core -y
ansible --version
ssh-add -l
ansible-inventory -i inventory.ini --graph
```

Confirm Amazon Linux 2023 and a forwarded identity. Make a first SSH connection to each managed node's private IP listed in the inventory, compare the host key fingerprint with the corresponding EC2 system log, accept the verified key, and `exit` back to the controller. Do not disable host-key checking.

## 5. Deploy and validate

On the controller:

```bash
ansible webservers -i inventory.ini -m ping
ansible-playbook -i inventory.ini playbook.yml --syntax-check
ansible-playbook -i inventory.ini playbook.yml
ansible-playbook -i inventory.ini validate.yml
```

Expect all three ping responses and zero unreachable/failed tasks. The validation playbook verifies NGINX state, boot enablement, HTTP 200 locally on each server, and HTTP 200 from the controller using private IPs. It does not expose the web servers to the public internet.

If a task stalls, investigate a single server using `--limit WebServer1`, then follow the [RCA](troubleshooting.md). To check idempotency, run the playbook again; installation and service tasks should report no change when the desired state is already present.

## 6. Clean up

Exit the controller, return to the Terraform directory on your Mac, and run:

```bash
terraform plan -destroy
terraform destroy
```

Review the proposed deletions before confirming. Terraform destroys only the resources it manages; the pre-existing key pair and original manually created lab VPC/resources remain separate. Release any originally allocated Elastic IPs and terminate/delete any original unused resources through your authorized AWS workflow. Verify the AWS console and billing afterward.

**Authoring status:** YAML and local file structure were statically checked. The new Terraform/Ansible code requires actual CLI validation and deployment in your AWS environment before claiming new test results.
