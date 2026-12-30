#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT_FILE="${1:-${ROOT_DIR}/ansible/inventory.ini}"
ANSIBLE_USER="${ANSIBLE_USER:-ec2-user}"

if [[ "${OUTPUT_FILE}" != /* ]]; then
  OUTPUT_FILE="${ROOT_DIR}/${OUTPUT_FILE}"
fi

mkdir -p "$(dirname "${OUTPUT_FILE}")"

terraform -chdir="${ROOT_DIR}/terraform" output -json webserver_private_ips |
  ANSIBLE_USER="${ANSIBLE_USER}" OUTPUT_FILE="${OUTPUT_FILE}" python3 -c '
import json
import os
import sys

payload = json.load(sys.stdin)
addresses = payload.get("value", {})

if not addresses:
    raise SystemExit("No webserver_private_ips output found. Apply Terraform first.")

lines = ["[webservers]"]
for name, address in sorted(addresses.items()):
    if not address:
        raise SystemExit(f"Missing private IP for {name}.")
    lines.append(f"{name} ansible_host={address}")

ansible_user = os.environ.get("ANSIBLE_USER", "ec2-user")
lines.extend(["", "[webservers:vars]", f"ansible_user={ansible_user}"])

output_path = os.environ["OUTPUT_FILE"]
with open(output_path, "w", encoding="utf-8") as inventory:
    inventory.write("\n".join(lines) + "\n")

print(f"Generated Ansible inventory: {output_path}")
'
