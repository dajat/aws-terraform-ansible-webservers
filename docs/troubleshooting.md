# Troubleshooting and Root Cause Analysis

## Objective and approach

Deploy three Amazon Linux 2023 EC2 web servers and an Ansible control node using AWS infrastructure, Terraform and SSH, then install and start NGINX using Ansible. This report documents the issues encountered during the lab and its preceding tool setup exercises. Screenshots substantiate the major findings; some early issues were reported in the troubleshooting discussion rather than captured in the selected evidence.

## 1. Toolchain setup and provisioning

| Symptom / error | Root cause or diagnosis | Resolution / preventive control |
| --- | --- | --- |
| GPG: `Can't check signature: No public key` | GPG did not have the signing public key needed to verify the AWS CLI installer | Obtain the official signing key from AWS instructions, import it, verify the full fingerprint against AWS documentation, and verify the exact installer/signature pair. |
| GPG: `no valid OpenPGP data found` | The supplied file was not a readable OpenPGP key; the exact contents were not established | Obtain the complete armored key from the official source rather than using an incomplete download or webpage. |
| macOS: `zsh: command not found: aws` | AWS CLI executable unavailable on the current PATH or installation incomplete | Install the correct macOS AWS CLI package, verify with `aws --version`, then configure authentication and test identity. |
| Terraform: module not installed | Referenced module dependencies not initialized | Run `terraform init` in the root working directory before planning. |
| `Invalid required_providers object` | Incorrect provider declaration nesting or syntax | Define the AWS provider source and version inside `terraform.required_providers`. |
| Invalid AMI identifier (e.g. OS name or malformed ID) / `InvalidAMIID.NotFound` | An AMI ID was malformed, unavailable, obsolete, or not registered in the configured region | Select a valid regional x86_64 Amazon Linux AMI. The reusable implementation resolves the AWS-maintained SSM public parameter rather than hardcoding an old ID. |
| `invalid AWS Region: us-east-1e` | Availability Zone supplied in place of AWS Region | Use `us-east-1` in the provider; use an AZ in the subnet configuration. |
| `Unsupported`: t3.small in us-east-1e | Instance type unavailable in the requested AZ at that time | Select a supported AZ such as the lab's us-east-1b, or omit explicit AZ selection where appropriate. A subnet is bound to one AZ; an instance in that subnet inherits its AZ. |
| `FreeTierRestrictionError` (earlier exercise) | Requested configuration was restricted by the account's Free Tier eligibility | Choose an eligible instance or explicitly accept billed resources; verify offerings and costs before applying. |
| `VPCIdNotSpecified` / no matching subnet | No default VPC or selected subnet absent from the configured region/VPC | Use an explicit custom VPC/subnet and security group IDs from the same VPC; verify Terraform region. |
| `InvalidKeyPair.NotFound: The key pair 'var.key_name' does not exist` | Quoted reference evaluated as a literal name; another declaration used a misspelled variable | Set `key_name = var.key_name` (no quotes) and define `key_name` as the regional EC2 key pair's actual name, not the filename of the private key. |

**Evidence / validation:** prior Terraform exercises and discussion established these error classes and the eventual creation of EC2 instances. The [three EC2 web servers provisioned](evidence/13-ec2-servers-provisioned.png) screenshot confirms the instances were created and running; status checks were still initializing at capture time. The selected public evidence focuses on the subsequent deployment and configuration troubleshooting. Do not commit Terraform state, plan files, real `.tfvars`, credential files, private keys or raw AWS configuration screenshots.

## 2. Network connectivity: SSH timeout

**Symptom:** SSH to the controller or a private EC2 IP from the Mac timed out on TCP port 22.

**Cause:** The original custom VPC route table contained local routes but no IPv4 default route to an internet gateway. The subnet did not auto-assign a public IPv4 address. Attaching an internet gateway to the VPC alone was insufficient; the subnet route table needed the default route, and the target instance needed a public IP for direct IPv4 internet communication. An edge association is not the ordinary subnet-to-internet route.

**Resolution:** Attached an internet gateway, added the route `0.0.0.0/0 → internet gateway` to the associated subnet route table, and associated an Elastic IP with the Ansible controller. Checked the security group permitted SSH; communication with web nodes could use VPC-local private IPs. In the reusable design, SSH to the controller is restricted to the administrator's /32; SSH to web servers is restricted to the controller's security group.

- [Before: route table lacked a default internet route](evidence/01-route-before.png)
- [After: default route added](evidence/02-route-after.png)

**Validation:** SSH into the Amazon Linux 2023 controller succeeded. Private-IP SSH from the controller to WebServer1 later succeeded. NACL changes were not required to assign a public IP; NACLs filter traffic, not addresses. If connectivity still fails, inspect subnet associations, SG rules, both NACL directions, routing, instance status, and listening SSH service.

## 3. Operating system and inventory syntax

**Symptom:** Running `sudo yum update -y` on the Mac prompted for a password. `uname` returned Darwin. Later, the playbook emitted `Expected key=value host variable assignment`, an empty inventory warning, and `skipping: no hosts matched`.

**Cause:** The installation command was initially executed on macOS, not the EC2 control node. The inventory used invalid INI host-variable syntax.

**Resolution:** SSH into the controller, verify `cat /etc/os-release` shows Amazon Linux 2023, install `ansible-core` with DNF, and use host aliases with correctly written variables:

```ini
[webservers]
WebServer1 ansible_host=10.0.0.11
WebServer2 ansible_host=10.0.0.12
WebServer3 ansible_host=10.0.0.13

[webservers:vars]
ansible_user=ec2-user
```

The addresses above are illustrative. The reusable Terraform creates an inventory with actual provisioned private IPs. Validate with `ansible-inventory -i inventory.ini --graph` before running a playbook.

[Original inventory parse failure](evidence/03-inventory-parse-error.png)

## 4. SSH authentication and host identity

**Symptom:** `Permission denied (publickey,gssapi-keyex,gssapi-with-mic)`. All three web nodes showed `unreachable=1`. After reconnecting to the controller without agent forwarding, `ssh-add -l` returned `Could not open a connection to your authentication agent`.

**Cause:** SSH networking succeeded, but the controller did not have an available client identity for authentication to the managed nodes. New-server SSH host-key prompts were also waiting for verification.

**Resolution:** Confirmed the EC2 launch key pair, loaded the private key into the Mac's SSH agent, and connected to the trusted control node using `ssh -A`. The controller could then request signatures from the agent without storing the private key on EC2. Checked `ssh-add -l` on the controller, verified each new host fingerprint using the corresponding EC2 system log, and completed host-key confirmation. SSH agent forwarding is session-specific: reconnect using `-A` when needed; use only with trusted hosts and close the session promptly.

```bash
# On Mac
ssh-add ~/path/to/lab-key.pem
ssh -A -i ~/path/to/lab-key.pem ec2-user@CONTROLLER_PUBLIC_IP
# On controller
ssh-add -l
ansible webservers -i inventory.ini -m ping
```

[Unreachable recap](evidence/04-ssh-authentication-failure.png) → [All three nodes returned pong](evidence/05-ansible-ping-success.png).

The Python interpreter discovery warning reported Python 3.9; it was informational in this run, not a connectivity failure. The ping module confirms SSH and usable Python execution, not ICMP reachability or HTTP service health.

## 5. Package manager mismatch

**Symptom:** After fact gathering succeeded, `Update apt cache` failed with `[Errno 2] No such file or directory: b'apt-get'` and a missing `python3-apt` dependency. NGINX was absent; `systemctl status nginx` returned `Unit nginx.service could not be found`.

**Cause:** The original playbook used APT, appropriate for Debian/Ubuntu, on Amazon Linux 2023, which uses DNF. The failed task prevented installation and service start.

**Resolution:** Changed the playbook to `ansible.builtin.dnf` with `update_cache: true`, installed `nginx` with `state: present`, and started the service. The reusable playbook additionally ensures it is enabled at boot.

- [APT task failures](evidence/06-apt-module-failure.png)
- [Corrected DNF YAML](evidence/07-corrected-dnf-playbook.png)

## 6. DNF cache timeout: isolate the fault

**Symptom:** The corrected playbook stalled on `Update cache`. WebServer1 completed after it received a public IP in the original lab, but WebServer2 and WebServer3 did not.

**Diagnostic process:**

1. Verified Ansible connectivity to all three nodes.
2. Limited the play to WebServer1 with `--limit WebServer1`, decoupling package access from SSH connectivity.
3. SSH'd into WebServer2 and tested DNF directly with:
   ```bash
   sudo timeout 60s dnf -v makecache --refresh
   echo $?
   ```
   [The DNF test stalled during repository download](evidence/14-dnf-cache-stalled.png). Exit code **124** confirmed the command exceeded the timeout. The output showed a stall downloading the Amazon Linux repository data.
4. Compared AWS instance networking: WebServer1 had an Elastic IP, WebServer2 did not. The route to an internet gateway did not give a private-IP-only instance internet access.
5. Created a [**gateway-type S3 VPC endpoint**](evidence/15-s3-gateway-service.png) for the regional S3 service, associated it with the subnet route table, and allowed repository traffic.
6. Repeated the same DNF test on WebServer2: package metadata downloaded, the cache was created and the exit code was **0**.
7. Re-ran the playbook for WebServer2 and WebServer3:
   ```bash
   ansible-playbook -i inventory.ini playbook.yml --limit 'WebServer2,WebServer3'
   ```

**Root cause:** The two private-IP-only instances lacked a working outbound path to their regional Amazon Linux package repositories. The S3 gateway endpoint restored repository connectivity without requiring public IPs for those instances or a NAT gateway. It does not provide arbitrary internet access.

**Evidence:** [Gateway endpoint available](evidence/08-s3-endpoint-available.png) · [DNF cache created](evidence/09-dnf-cache-success.png) · [WebServer1 recap](evidence/10-webserver1-play-recap.png) · [WebServer2/3 recap](evidence/12-webserver2-3-play-recap.png).

## 7. Final verification and lessons

| Check | Observed outcome |
| --- | --- |
| Ansible ping | Three managed nodes returned pong |
| Targeted playbook runs | All three nodes completed with ok=4, changed=2, unreachable=0, failed=0 |
| NGINX on WebServer1 | Service active/running, enabled, configuration test successful |
| NGINX on WebServer2 and WebServer3 | Installation and service-start tasks completed successfully |
| HTTP response and repeated-run idempotency | Not captured in original lab; new validation playbook provides follow-up checks |

[Original WebServer1 service status](evidence/11-webserver1-nginx-active.png)

The main lesson: isolate the failing layer rather than treating every error as an application bug. Provisioning, routing, authentication, configuration syntax, operating system compatibility, repository access, and service validation are distinct checkpoints.

### Future improvements

- Separate public and private subnets across Availability Zones and use a load balancer for highly available public HTTP(S).
- Replace forwarded SSH access with a properly configured AWS Systems Manager approach or a dedicated, constrained automation identity.
- Restrict the gateway endpoint policy to needed repository buckets and actions; use least-privilege AWS roles.
- Add CI checks (`terraform fmt -check`, `terraform validate`, Ansible syntax check and lint), remote state with encryption/locking, and automated smoke tests.
- Pin or deliberately update the AMI for production reproducibility rather than automatically replacing servers on AMI changes.

## References

- [AWS CLI installation and signature verification](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)
- [AWS EC2: troubleshoot SSH connections](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/TroubleshootingInstancesConnecting.html)
- [AWS VPC: internet gateways](https://docs.aws.amazon.com/vpc/latest/userguide/VPC_Internet_Gateway.html)
- [AWS VPC: S3 gateway endpoints](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-s3.html)
- [Amazon Linux 2023: package management](https://docs.aws.amazon.com/linux/al2023/ug/package-management.html)
- [Ansible: inventory guide](https://docs.ansible.com/ansible/latest/inventory_guide/intro_inventory.html)
- [Ansible: DNF module](https://docs.ansible.com/ansible/latest/collections/ansible/builtin/dnf_module.html)
