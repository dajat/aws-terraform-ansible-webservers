# AWS Infrastructure Provisioning & Configuration Automation

**AWS EC2 · VPC · Terraform · Ansible · Amazon Linux 2023 · NGINX**

I built this project to automate EC2 provisioning and consistently configure three web servers using Infrastructure as Code (IaC) and Ansible. Throughout the deployment, I isolated failures across provisioning, networking, authentication, and package management before validating the final configuration.

## Business problem

Manually provisioning infrastructure and configuring servers individually introduces configuration drift, inconsistent deployments, and operational overhead. I separated infrastructure provisioning from configuration management to establish a repeatable deployment process and a consistent web server baseline.

## Architecture

```mermaid
flowchart TD
    Mac["Administrator / MacBook"]
    IGW["Internet gateway"]
    S3["Regional S3 package repositories"]
    subgraph VPC["AWS VPC · us-east-1"]
        subgraph Subnet["Single subnet · us-east-1b"]
            C["Ansible controller · Elastic IP"]
            W1["WebServer1 · private IP"]
            W2["WebServer2 · private IP"]
            W3["WebServer3 · private IP"]
        end
        RT["Route table · local + IGW + S3 prefix route"]
        EP["S3 gateway endpoint"]
    end
    Mac -->|"SSH 22 · admin IP only"| IGW
    IGW --> C
    C -->|"SSH 22 / HTTP 80"| W1
    C -->|"SSH 22 / HTTP 80"| W2
    C -->|"SSH 22 / HTTP 80"| W3
    W1 -->|"HTTPS 443"| RT
    W2 -->|"HTTPS 443"| RT
    W3 -->|"HTTPS 443"| RT
    RT --> EP
    EP --> S3
```

The diagram illustrates the refined, reusable design based on the original lab. The controller has an Elastic IP; the three managed nodes use private IPv4 addresses. A regional S3 gateway endpoint provides package repository connectivity. The single subnet has an internet gateway route, so this is a single-AZ lab rather than a production private-subnet architecture.

## Implementation walkthrough

### 1. Configure the toolchain and provision EC2 instances

I configured the AWS CLI on my Mac, initialized Terraform, and defined resources for the three EC2 web servers. I also used a separate EC2 instance as the Ansible controller. During provisioning, I encountered an invalid AMI, an incorrectly configured AWS region, an unsupported instance type in the selected Availability Zone, and an invalid SSH key pair reference.

I corrected the region to `us-east-1`, selected a compatible subnet and AMI, and replaced the quoted key pair variable with an actual Terraform variable reference.

```bash
terraform init
terraform validate
terraform plan
terraform apply
```

**Result:** Three EC2 web servers were provisioned successfully.

[EC2 provisioning evidence](docs/evidence/13-ec2-servers-provisioned.png) · [Terraform configuration](terraform/)

### 2. Establish network connectivity

When I attempted to SSH into the Ansible controller, the connection timed out. I examined the VPC subnet and route table and discovered that the IPv4 default route to an internet gateway was missing. I configured the route, associated an Elastic IP with the controller, and ensured SSH connectivity was permitted.

| Before | After |
| --- | --- |
| Local VPC routes only | Default IPv4 route to the internet gateway |
| Controller lacked a public IPv4 address | Elastic IP associated with the controller |

**Result:** I successfully connected to the Ansible controller from my Mac.

[Route table before](docs/evidence/01-route-before.png) · [Route table after](docs/evidence/02-route-after.png)

### 3. Install Ansible and configure the inventory

I initially attempted to install Ansible from my local macOS terminal. After connecting to EC2 and checking the operating system, I confirmed the controller was running Amazon Linux 2023 and installed Ansible Core using DNF.

```bash
cat /etc/os-release
sudo dnf install ansible-core -y
```

I created an INI inventory using the managed nodes' private IP addresses. The first playbook execution failed because of incorrect host-variable syntax. I corrected the inventory to use the `ansible_host` assignment format.

```ini
[webservers]
WebServer1 ansible_host=10.0.0.11
WebServer2 ansible_host=10.0.0.12
WebServer3 ansible_host=10.0.0.13

[webservers:vars]
ansible_user=ec2-user
```

The addresses above are examples; the reusable implementation generates the inventory from Terraform outputs.

[Inventory parsing failure](docs/evidence/03-inventory-parse-error.png)

### 4. Resolve SSH authentication failures

After correcting the inventory, Ansible reported that all three hosts were unreachable due to public-key authentication failures. Network communication was working, but the controller lacked a usable SSH client identity.

I loaded the key into my local SSH agent, reconnected to the trusted controller with agent forwarding, verified the host fingerprints, and tested connectivity.

```bash
# On the Ansible controller
ssh-add -l
ansible webservers -i inventory.ini -m ping
```

**Result:** All three managed nodes returned `pong`, confirming SSH authentication and Python execution.

[Authentication failure](docs/evidence/04-ssh-authentication-failure.png) · [Successful connectivity test](docs/evidence/05-ansible-ping-success.png)

### 5. Correct the Ansible playbook

The next execution passed fact gathering but failed during the package update because the playbook used APT, which was incompatible with Amazon Linux 2023. I replaced the APT tasks with DNF and configured the NGINX package and service.

```yaml
- name: Install NGINX
  ansible.builtin.dnf:
    name: nginx
    state: present

- name: Ensure NGINX is running
  ansible.builtin.service:
    name: nginx
    state: started
    enabled: true
```

**Result:** I resolved the package manager incompatibility. The reusable playbook also ensures service enablement at boot.

[APT failure](docs/evidence/06-apt-module-failure.png) · [Corrected playbook](ansible/playbook.yml)

### 6. Isolate and resolve package repository timeouts

Although the corrected playbook could reach all three servers, the DNF cache refresh stalled on WebServer2 and WebServer3. I isolated the failure by targeting individual hosts and running the package operation directly on WebServer2.

```bash
sudo timeout 60s dnf -v makecache --refresh
echo $?
```

The test returned exit code `124`, confirming a timeout. Comparing instance networking revealed that WebServer1 had an Elastic IP while WebServer2 did not. The private-IP-only nodes lacked a working path to their regional package repositories.

I created an S3 gateway VPC endpoint and associated it with the subnet route table. Repeating the DNF test returned exit code `0`, confirming successful repository access without requiring a public IP on every managed node.

[DNF timeout](docs/evidence/14-dnf-cache-stalled.png) · [S3 gateway endpoint](docs/evidence/08-s3-endpoint-available.png) · [Successful cache refresh](docs/evidence/09-dnf-cache-success.png)

### 7. Deploy and validate NGINX

After restoring repository connectivity, I completed the Ansible deployment on the remaining web servers.

```bash
ansible-playbook -i inventory.ini playbook.yml --limit 'WebServer2,WebServer3'
```

I reviewed the play recaps for all three hosts and independently verified the NGINX service status on WebServer1.

## Results

| Managed node | Successful tasks | Changed | Unreachable | Failed |
| --- | ---: | ---: | ---: | ---: |
| WebServer1 | 4 | 2 | 0 | 0 |
| WebServer2 | 4 | 2 | 0 | 0 |
| WebServer3 | 4 | 2 | 0 | 0 |

![Successful NGINX deployment on WebServer2 and WebServer3](docs/evidence/12-webserver2-3-play-recap.png)

**Outcome:** All three web servers completed the NGINX installation and service-start tasks with zero failed tasks and zero unreachable hosts. WebServer1 was independently verified as active and enabled.

[WebServer1 play recap](docs/evidence/10-webserver1-play-recap.png) · [NGINX service status](docs/evidence/11-webserver1-nginx-active.png)

## Engineering lessons and design improvements

The project reinforced the importance of validating each layer independently: infrastructure provisioning, routing, SSH authentication, inventory parsing, OS compatibility, repository access, and application service health.

I used these findings to inform the reusable infrastructure design in this repository:

- Regional AMI discovery using SSM Parameter Store rather than hardcoded AMI IDs.
- Terraform-generated inventory and separate security groups for the controller and managed nodes.
- Controller-only public IPv4 access, administrator CIDR restriction, encrypted root volumes and required IMDSv2.
- S3 gateway endpoint routing and a desired-state Ansible playbook.

For production, I would implement multi-AZ public/private subnets, a TLS-enabled load balancer, constrained automation identities or Systems Manager access, least-privilege IAM and endpoint policies, encrypted remote state with locking, CI-based validation, monitoring and recovery testing.

## Project documentation

- [Terraform infrastructure](terraform/)
- [Ansible configuration](ansible/)
- [Deployment runbook](docs/deployment.md)
- [Troubleshooting and root cause analysis](docs/troubleshooting.md)
- [Original deployment evidence](docs/evidence/README.md)
- [Additional validation playbook](ansible/validate.yml)

**Implementation status:** The results document the original deployment. The current Terraform and Ansible files incorporate subsequent design improvements and have not been redeployed or validated with their respective CLIs. HTTP checks and repeat-run idempotency testing are follow-up validation, not recorded original lab results.
