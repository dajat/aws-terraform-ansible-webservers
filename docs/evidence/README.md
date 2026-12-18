# Original lab evidence

Selected original screenshot excerpts are cropped and, where necessary, opaquely redacted for public portfolio use. Screenshots containing credentials or unnecessary identifying details were excluded entirely. These excerpts represent the original lab, not a new deployment of the redacted public files.

| Evidence | What it demonstrates |
| --- | --- |
| [01 — Route before](01-route-before.png) | Only local routes; no IPv4 default route |
| [02 — Route after](02-route-after.png) | IPv4 default route added |
| [03 — Inventory parse error](03-inventory-parse-error.png) | Invalid INI variable assignment; no hosts matched |
| [04 — SSH failure](04-ssh-authentication-failure.png) | Three unreachable hosts |
| [05 — Ansible ping success](05-ansible-ping-success.png) | Three hosts returning pong |
| [06 — APT module failure](06-apt-module-failure.png) | Missing apt-get on Amazon Linux |
| [07 — Corrected DNF playbook](07-corrected-dnf-playbook.png) | DNF used in place of APT |
| [08 — Gateway endpoint available](08-s3-endpoint-available.png) | Gateway-type endpoint created |
| [09 — DNF cache success](09-dnf-cache-success.png) | Metadata download and cache creation after endpoint |
| [10 — WebServer1 recap](10-webserver1-play-recap.png) | Zero failures, zero unreachable |
| [11 — NGINX active on WebServer1](11-webserver1-nginx-active.png) | Service loaded, enabled, running |
| [12 — WebServer2/3 play recap](12-webserver2-3-play-recap.png) | NGINX install/start tasks and zero failures |

The original ZIP must remain private. Never publish AWS access keys, session tokens, private keys, full Terraform state, or screenshots containing credentials.

Additional setup and diagnosis:

- [13 — Three EC2 web servers provisioned](13-ec2-servers-provisioned.png)
- [14 — DNF stalled while downloading repository metadata](14-dnf-cache-stalled.png)
- [15 — Regional S3 gateway service selected](15-s3-gateway-service.png)
