# AWS EC2 Provisioning & NGINX Configuration with Terraform and Ansible

Infrastructure as Code (IaC) and configuration management lab demonstrating how to provision AWS EC2 instances, troubleshoot connectivity, and automate NGINX deployment.

**Tools:** AWS EC2, VPC, S3 gateway endpoint, Terraform, Ansible, Linux, SSH, Git

## Business problem

Manually provisioning multiple servers and configuring software on each creates inconsistent environments, longer deployment times, and unnecessary operational risk. In this project, I used Terraform to provision infrastructure and Ansible to configure three web servers consistently, while diagnosing infrastructure, authentication, and configuration failures.

## Architecture

The following diagram shows the reproducible lab design, which incorporates the lessons learned during troubleshooting.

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

The subnet has an internet gateway route, but the three managed servers do not receive public IPv4 addresses in the reusable design. Only the controller receives an Elastic IP; security groups restrict SSH and HTTP between the controller and managed nodes. The S3 gateway endpoint provides access to regional Amazon Linux repositories without a NAT gateway or public IP on each server.

## Troubleshooting highlights

| Issue | Root cause | Resolution |
| --- | --- | --- |
| EC2 deployment failed | Invalid AMI, region/AZ, and key pair configuration | Corrected instance parameters and variable references; reusable code retrieves the regional Amazon Linux AMI |
| SSH connection timed out | Missing internet route and public IPv4 address | Added an internet gateway route and associated an Elastic IP with the controller |
| Ansible could not identify servers | Invalid INI inventory assignment syntax | Used host aliases with `ansible_host=<private-ip>` |
| SSH authentication denied | Controller did not have access to the private key via a forwarded agent | Reconnected with SSH agent forwarding and verified host fingerprints |
| Package installation failed | Ubuntu/Debian APT module used against Amazon Linux 2023 | Replaced APT with DNF |
| DNF cache task stalled | Private-IP-only web servers lacked a path to regional package repositories | Associated an S3 gateway endpoint with the subnet route table |

See the [full troubleshooting and root cause analysis](docs/troubleshooting.md) for preparation issues, diagnostic commands, resolutions, and original evidence.

## Results from the original lab

| Managed node | Successful tasks | Changed | Unreachable | Failed |
| --- | ---: | ---: | ---: | ---: |
| WebServer1 | 4 | 2 | 0 | 0 |
| WebServer2 | 4 | 2 | 0 | 0 |
| WebServer3 | 4 | 2 | 0 | 0 |

![Original Ansible play recap for WebServer2 and WebServer3](docs/evidence/12-webserver2-3-play-recap.png)

All three nodes returned an Ansible ping response. The playbook completed successfully on WebServer1 and then on WebServer2 and WebServer3. NGINX was confirmed active and enabled on WebServer1 using `systemctl status nginx`. The installation and service-start tasks succeeded on the other two nodes.

## Repository

- [terraform/](terraform/) — VPC, subnet, routes, gateway endpoint, security groups, four EC2 instances, controller IP and inventory outputs
- [ansible/](ansible/) — NGINX playbook, example inventory, and additional service/HTTP validation
- [Deployment guide](docs/deployment.md) — reproduce and clean up the lab
- [Troubleshooting & RCA](docs/troubleshooting.md) — errors, root causes, and diagnostic methodology
- [Evidence index](docs/evidence/README.md) — curated screenshots from the original lab, cropped and redacted for public use

## Lessons learned

Successful provisioning does not guarantee application readiness. I verified the infrastructure layer first, then network connectivity, SSH authentication, inventory parsing, OS compatibility, package repository access, and finally the application service. This mirrors a QA root-cause-analysis approach applied to cloud infrastructure and DevOps.

**Scope:** This is a single-AZ learning lab, not a production or highly available architecture. The included Terraform and Ansible files are reconstructed improvements based on the original project; the original results are documented separately. The new code has not been deployed or validated with the Terraform/Ansible CLI in the authoring environment. HTTP checks and a repeat-run idempotency test are included as follow-up validation, not historical results.
