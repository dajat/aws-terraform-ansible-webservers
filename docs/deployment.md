# Reproduce the original lab

This guide describes the original project rather than an expanded infrastructure design. Terraform manages only three EC2 web servers. The controller, VPC, subnet, security groups, internet gateway, Elastic IPs and S3 gateway endpoint must be configured separately. This lab may incur AWS charges; check pricing and account eligibility before provisioning.

## 1. Prepare your AWS environment

- Install the AWS CLI and Terraform on your local computer.
- Configure an authorized AWS identity and verify it with `aws sts get-caller-identity`.
- In us-east-1, use an existing VPC and subnet in an Availability Zone that supports t3.small (the original lab used us-east-1b).
- Create or select an existing regional EC2 key pair. Keep the private key on your own computer.
- Configure security groups so the controller can use SSH from your administrator IP and managed nodes accept SSH from the controller. Confirm the subnet's routes and network ACLs allow the required traffic.

## 2. Prepare the Terraform source

The public Terraform files retain the original three instance blocks, AWS provider configuration and key pair variable. Replace each `REPLACE_WITH_YOUR_SUBNET_ID` in main.tf with the existing subnet ID and the key pair placeholder in variables.tf with an existing key pair name. These are environment-specific values.

The hardcoded AMI is the original lab image. Confirm it exists in the configured region and is appropriate for Amazon Linux 2023 and the selected instance type; update it if unavailable. The AMI comment in the original file said Amazon Linux 2, but the original OS and AMI evidence show Amazon Linux 2023.

```bash
cd terraform
terraform init
terraform validate
terraform plan
```

Review the plan and AWS charges. If the plan contains the expected three instances, apply it:

```bash
terraform apply
```

Never publish Terraform state, backup state, plan files, credentials, or private keys. The original state confirmed that only web1, web2 and web3 were managed by Terraform, and had no output values.

## 3. Configure the controller and network in AWS

Use a separate Amazon Linux 2023 EC2 instance as the Ansible controller. The original lab used an internet gateway route and Elastic IP to reach the controller from the Mac. Confirm the subnet route table has an appropriate default route to an internet gateway attached to the VPC, and use the controller's public IPv4 address for direct SSH. Restrict controller inbound SSH to your administrator IP, and restrict managed-node inbound SSH to the controller. Avoid making SSH publicly accessible.

The Terraform files do not create these network components or the controller. In the original lab WebServer1 later received an Elastic IP; WebServer2 and WebServer3 remained private-IP-only.

To support Amazon Linux package retrieval on nodes without public IPs, create the regional S3 service gateway endpoint, associate it with the subnet's route table, and verify outbound HTTPS and the endpoint policy allow the required repository traffic. The endpoint is not a general internet connection.

## 4. Prepare Ansible and SSH

Copy the example inventory into a local untracked inventory.ini file. Replace the illustrative private IP values with the actual IPv4 addresses from the EC2 console. Transfer the inventory and playbook to the control server using your authorized SSH connection.

From your local machine, load the correct private key into the SSH agent and reconnect to the trusted controller using agent forwarding:

```bash
ssh-add ~/.ssh/YOUR_LAB_KEY.pem
ssh -A ec2-user@CONTROLLER_PUBLIC_IP
```

Use your actual key path and controller IP. Verify host key fingerprints; do not disable SSH host key checking or copy private keys onto EC2. Agent forwarding is session-specific and should be used only with a trusted controller.

On the controller, install Ansible and validate connectivity:

```bash
cat /etc/os-release
sudo dnf install ansible-core -y
ssh-add -l
ansible webservers -i inventory.ini -m ping
```

## 5. Run and verify

Run the corrected playbook from the controller:

```bash
ansible-playbook -i inventory.ini playbook.yml
```

Review the recap. To isolate a failure, run the playbook with `--limit WebServer1`. If DNF stalls, test independently with `sudo timeout 60s dnf -v makecache --refresh` and check `echo $?` immediately after the command. Refer to the [original troubleshooting report](troubleshooting.md).

Check NGINX on a managed web server:

```bash
systemctl status nginx --no-pager
```

The original play recaps recorded zero failures and no unreachable nodes. WebServer1's service status independently confirmed it was running and enabled. No HTTP response or repeat-run idempotency test was recorded.

## 6. Clean up

From your local Terraform directory, review and run `terraform destroy` when the lab is finished. This manages only the three Terraform-created instances, not the separately created network, controller or Elastic IPs. Review and remove unused lab resources separately in the AWS Console. Do not delete resources you still need.

**Note:** The public source is a redacted copy of the original files. It requires the Environment-specific values above; the public copy has not been redeployed or validated with Terraform or Ansible CLI.
