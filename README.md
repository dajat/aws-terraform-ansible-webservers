# AWS Infrastructure Provisioning & Configuration Automation

**AWS · Terraform · Ansible · Amazon Linux 2023 · NGINX**

I built this project to learn how to create AWS servers automatically with Terraform, then configure them consistently using Ansible. Instead of installing the same software on three servers by hand, I used one playbook to manage them from a central server.

## What I built

- **Three EC2 web servers:** Virtual machines created by Terraform, each using the t3.small instance type and Amazon Linux 2023.
- **One Ansible controller:** A separate EC2 instance used to connect to and configure the web servers.
- **AWS network:** An existing VPC and subnet, with internet gateway routing and Elastic IPs configured through the AWS Console.
- **S3 gateway endpoint:** Added to resolve package download timeouts on servers without public IPv4 addresses.

Terraform created the three web servers. The VPC, networking changes, controller, and endpoint were managed separately in the lab. The original Terraform state confirms three managed EC2 resources: web1, web2 and web3.

## Architecture

```mermaid
flowchart TD
    Mac["My MacBook"]
    IGW["Internet gateway"]
    subgraph VPC["AWS VPC - us-east-1"]
        subgraph Subnet["Existing subnet - us-east-1b"]
            A["Ansible controller - Elastic IP"]
            W1["WebServer1 - NGINX - later assigned Elastic IP"]
            W2["WebServer2 - NGINX - private IPv4"]
            W3["WebServer3 - NGINX - private IPv4"]
        end
        S3EP["S3 gateway endpoint - added during troubleshooting"]
    end
    Repos["Amazon Linux package repositories"]
    Mac -->|"SSH"| IGW
    IGW --> A
    A -->|"SSH using private IPs"| W1
    A -->|"SSH using private IPs"| W2
    A -->|"SSH using private IPs"| W3
    W2 -->|"HTTPS package downloads"| S3EP
    W3 -->|"HTTPS package downloads"| S3EP
    S3EP --> Repos
```

The diagram shows the original lab after the connectivity fixes. WebServer1 was assigned an Elastic IP during troubleshooting; the other two web servers did not require public IP addresses.

## Step 1: Create the web servers with Terraform

I installed the AWS CLI and Terraform, configured the AWS provider for the us-east-1 region, and wrote three EC2 resource blocks in main.tf. Each block specifies the server's operating system image (AMI), size, subnet, SSH key pair and name.

I encountered invalid AMI, region, Availability Zone and key pair errors. I corrected the settings, selected the compatible subnet in us-east-1b, and used an unquoted variable reference for the existing key pair.

```bash
terraform init
terraform plan
terraform apply
```

**Result:** All three web servers were created. [See provisioning evidence](docs/evidence/13-ec2-servers-provisioned.png).

## Step 2: Fix connectivity to the Ansible controller

When I attempted to connect to the controller from my MacBook using SSH, the connection timed out. I checked the VPC and discovered that its route table only had local routes. I added the IPv4 default route to the internet gateway and associated an Elastic IP with the controller.

This provided an internet access path to the controller, subject to the security group allowing SSH.

[Before: missing internet route](docs/evidence/01-route-before.png) · [After: internet route added](docs/evidence/02-route-after.png)

## Step 3: Install Ansible and configure the inventory

I connected to the controller, confirmed it was running Amazon Linux 2023, and installed Ansible.

```bash
cat /etc/os-release
sudo dnf install ansible-core -y
```

Ansible uses an inventory file to identify the servers it should manage. My first inventory contained incorrect syntax, which meant Ansible could not find the hosts. I corrected each entry to use a server name followed by an ansible_host variable.

[Inventory syntax error](docs/evidence/03-inventory-parse-error.png) · [Example inventory](ansible/inventory.ini.example)

## Step 4: Resolve SSH authentication errors

Ansible could reach the web servers, but the SSH keys could not be used to authenticate from the controller. I loaded my private key into the SSH agent on my Mac and reconnected to the trusted controller with SSH agent forwarding. This allowed the controller to use my SSH identity without copying the private key onto EC2.

```bash
ssh-add -l
ansible webservers -i inventory.ini -m ping
```

**Result:** All three servers returned pong.

[Authentication failure](docs/evidence/04-ssh-authentication-failure.png) · [Successful connectivity](docs/evidence/05-ansible-ping-success.png)

## Step 5: Correct the NGINX playbook

The playbook originally used APT, the package manager commonly used by Ubuntu. My servers were running Amazon Linux 2023, which uses DNF. I replaced the APT tasks with DNF so Ansible could refresh the package cache, install NGINX and start the service.

[APT error](docs/evidence/06-apt-module-failure.png) · [Corrected playbook screenshot](docs/evidence/07-corrected-dnf-playbook.png) · [Ansible playbook](ansible/playbook.yml)

## Step 6: Resolve the package download timeout

The corrected playbook stalled while updating the package cache. WebServer1 had a public IPv4 address, but WebServer2 and WebServer3 did not. I tested the DNF package cache directly on WebServer2.

```bash
sudo timeout 60s dnf -v makecache --refresh
echo $?
```

The initial test returned exit code 124, indicating a timeout. I created an S3 gateway endpoint and associated it with the subnet route table. This gave the private-IP-only servers a route to the regional Amazon Linux repositories without adding a public IP to each server.

**Result:** The package cache refresh succeeded and returned exit code 0.

[Endpoint available](docs/evidence/08-s3-endpoint-available.png) · [Successful package cache refresh](docs/evidence/09-dnf-cache-success.png)

## Step 7: Run the playbook and verify the results

I reran the playbook for the remaining web servers and checked the final deployment results.

| Server | Successful tasks | Changed | Unreachable | Failed |
| --- | ---: | ---: | ---: | ---: |
| WebServer1 | 4 | 2 | 0 | 0 |
| WebServer2 | 4 | 2 | 0 | 0 |
| WebServer3 | 4 | 2 | 0 | 0 |

![Successful NGINX deployment on WebServer2 and WebServer3](docs/evidence/12-webserver2-3-play-recap.png)

The Ansible runs successfully installed and started NGINX on all three web servers. I independently verified that the service was active and enabled on WebServer1 using systemctl.

[WebServer1 play recap](docs/evidence/10-webserver1-play-recap.png) · [NGINX service status](docs/evidence/11-webserver1-nginx-active.png)

## Project files

| File | Purpose |
| --- | --- |
| [terraform/main.tf](terraform/main.tf) | Original three EC2 resource blocks |
| [terraform/provider.tf](terraform/provider.tf) | Original AWS provider version and region |
| [terraform/variables.tf](terraform/variables.tf) | Original key pair variable |
| [ansible/inventory.ini.example](ansible/inventory.ini.example) | Example of the corrected inventory using illustrative IPs |
| [ansible/playbook.yml](ansible/playbook.yml) | Transcription of the corrected playbook shown in the lab evidence |
| [Deployment guide](docs/deployment.md) | How to reproduce the original workflow |
| [Troubleshooting and RCA](docs/troubleshooting.md) | Errors, diagnostics and fixes |
| [Screenshot evidence](docs/evidence/README.md) | Redacted evidence from the original project |

## What I learned

This project demonstrated that successfully creating a server does not guarantee that it is reachable or that software can be installed on it. I learned to validate infrastructure provisioning, network routing, SSH authentication, inventory syntax, and application dependencies separately before verifying deployment results. I applied my QA experience in root cause analysis to cloud infrastructure troubleshooting.

**Source and scope:** The Terraform source is from the original project, with the subnet and key pair name replaced by placeholders and the original incorrect Amazon Linux 2 comment corrected to Amazon Linux 2023. No private keys, state files or credentials are published. The AMI ID is the one used in the original lab; check its availability before reuse. The recorded results are from the original runs, not a new deployment of these public files. No HTTP response or repeat-run idempotency results were recorded.
