# AWS Infrastructure Provisioning & Configuration Automation

**Terraform · Ansible · AWS EC2 · VPC · Amazon Linux 2023 · NGINX**

A reproducible AWS infrastructure design that separates resource provisioning from operating system configuration. Terraform defines the network and compute resources; Ansible manages NGINX across three EC2 instances. The project documents the deployment, failure isolation, corrective actions, and validation of the original environment.

## Engineering objective

Reduce configuration drift and manual deployment overhead by defining infrastructure declaratively and applying a consistent configuration baseline to managed hosts. Maintain a controlled administrative access path and provide package repository connectivity without assigning public IPv4 addresses to every web server.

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

The diagram represents the refined, reusable infrastructure design, not an exact snapshot of the original deployment.

| Design decision | Engineering rationale |
| --- | --- |
| Terraform-managed VPC, routing, and EC2 resources | Makes the infrastructure definition reviewable and repeatable |
| Regional AMI discovery through SSM Parameter Store | Avoids hardcoded, region-dependent AMI IDs; AMI changes require plan review |
| Dedicated Ansible controller and three private-addressed managed nodes | Centralizes configuration management and limits public exposure |
| Controller-only Elastic IP and security group restrictions | Limits administrative SSH to an administrator /32 and managed-node SSH/HTTP access to the controller |
| Regional S3 gateway endpoint | Provides Amazon Linux repository access without a NAT gateway or public IP per managed node |
| Encrypted root volumes and required IMDSv2 | Establishes a basic EC2 security baseline |
| Terraform-generated Ansible inventory and desired-state playbook | Aligns inventory with provisioned private IPs and reduces manual configuration errors |

**Design constraint:** The implementation uses one subnet with an Internet Gateway route in a single Availability Zone. Managed nodes have no public IPv4 addresses; this is not a multi-AZ, production-ready private-subnet architecture.

## Incident analysis and remediation

The original deployment exposed distinct failures across provisioning, transport, authentication, configuration management, and dependency access.

| Symptom | Root cause | Corrective action |
| --- | --- | --- |
| EC2 launch failure | Invalid regional AMI, AZ selection, or key pair reference | Corrected provider and instance parameters; parameterized AMI and key pair selection |
| SSH connection timeout | Missing Internet Gateway route and public IPv4 address on the controller | Established the subnet's default route and associated an Elastic IP |
| Inventory parsing failure | Invalid INI host-variable assignment | Corrected host entries and validated the inventory |
| SSH public-key authentication failure | No usable forwarded identity on the controller | Restored SSH agent forwarding and verified host fingerprints |
| Package installation failure | APT module used against Amazon Linux 2023 | Switched configuration management to DNF |
| DNF cache timeout | Private-IP-only nodes could not reach regional package repositories | Associated an S3 gateway endpoint with the subnet route table |

**Key diagnostic finding:** Ansible connectivity succeeded while package operations stalled. Isolating the DNF cache refresh on WebServer2 yielded exit code 124 (timeout). After associating the S3 gateway endpoint, the same test returned exit code 0. Targeted playbook execution then completed successfully on WebServer2 and WebServer3.

[Full root cause analysis](docs/troubleshooting.md) · [Original failure and remediation evidence](docs/evidence/README.md)

## Deployment validation

Observed outcomes from the original lab:

| Managed node | Successful tasks | Changed | Unreachable | Failed |
| --- | ---: | ---: | ---: | ---: |
| WebServer1 | 4 | 2 | 0 | 0 |
| WebServer2 | 4 | 2 | 0 | 0 |
| WebServer3 | 4 | 2 | 0 | 0 |

![Original Ansible deployment recap for WebServer2 and WebServer3](docs/evidence/12-webserver2-3-play-recap.png)

All three managed nodes returned an Ansible ping response. NGINX installation and service-start tasks completed on all three nodes; WebServer1 was independently verified as active and enabled using `systemctl`.

The repository includes additional HTTP 200 and service-state checks in the validation playbook. These checks and a repeat-run idempotency test remain follow-up validation, not recorded original lab results.

## Implementation and operations

- [Terraform configuration](terraform/) — network, compute, security groups, endpoint, inventory outputs and configurable inputs.
- [Ansible playbook](ansible/playbook.yml) — DNF cache refresh, NGINX installation and service management.
- [Validation playbook](ansible/validate.yml) — service health, boot enablement and HTTP checks.
- [Deployment runbook](docs/deployment.md) — prerequisites, plan review, deployment, validation and resource cleanup.
- [Troubleshooting and RCA](docs/troubleshooting.md) — diagnostic commands, evidence and preventive controls.

## Production readiness considerations

For a production workload, the design would require separate public and private subnets across Availability Zones, an Application Load Balancer with TLS, a constrained automation identity (or Systems Manager access), least-privilege endpoint/IAM policies, encrypted remote state with locking, and CI-based IaC and configuration validation. A controlled AMI lifecycle, monitoring, and recovery testing would also be necessary.

**Implementation status:** The successful results above come from the original environment. The current Terraform and Ansible files incorporate subsequent design improvements but have not been redeployed or validated with their respective CLIs. No production deployment, availability target, or performance improvement is claimed.
