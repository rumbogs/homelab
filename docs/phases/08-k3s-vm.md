# 08: k3s VM from code

- Plan phase: 2 (Terraform + k3s + Flux), rows 08–10 in one session
- Tags: TF K8S SEC

## Goal

Create a VM on the Proxmox host with Terraform, install k3s on it with
Ansible, and run `kubectl get nodes` from the Mac. Then replace the VM once,
to prove that it can be rebuilt from code.

## Context

- The state bucket from phase 07 works. This stack uses the same bucket with
  its own key, `terraform/proxmox.tfstate`.
- The host runs Proxmox VE 9.2 with 8 threads and 32 GB of RAM. About 220 GB
  is free on `local-lvm`, the NVMe storage for VM disks.
- 11 containers run on it and keep running. Nothing here changes them.
- VM ID 120 is free. The VM is Debian 13.
- Real addresses stay out of the repo. They go in two gitignored files:
  `terraform/proxmox/terraform.tfvars` and `ansible/inventory.local.yml`.
- The API token goes in the macOS keychain, not in a file.

## For the tutor

There are three blanks, and all are choices. The comments hold everything
needed to answer. If the idea is right but the spelling isn't, give the
spelling. You never run commands on the server, `terraform apply` or the
playbook. Never ask to see the token. If an API call fails with 403, the
message names the missing privilege and path: help the user read it, and
write the fix down for the orchestrator.

- `create-token.sh` can't run twice. If it stops halfway, help the user
  remove what it already created (pool, user, roles), then run it again.
- If VM 120 is deleted by hand, `plan` may fail with a 403, because the pool
  no longer covers that ID. `terraform state rm` on the VM fixes it.

## Files

- `terraform/proxmox/create-token.sh`: 1 blank, where the token has power.
- `terraform/proxmox/main.tf`: 1 blank, the VM's memory. The image, disk and
  cloud-init are written.
- `ansible/k3s.yml`: 1 blank, which built-in extras to turn off.
- `terraform/proxmox/tests/`: a test that runs without the server.

## Concepts

- Provider: a plugin that turns resources into API calls. This one talks to
  Proxmox the way the AWS one talks to AWS.
- Proxmox permissions: user + role (list of privileges) + path. The path
  decides what a leaked token can reach.
- cloud-init: runs on first boot, reads a small attached disk and sets up the
  user, SSH key and network. That's how a copied image becomes your machine.
- Terraform creates the machine, Ansible configures what's inside it.
  Terraform remembers what it made in state. Ansible keeps no state: each
  task checks the machine and changes it only if needed.
- k3s: Kubernetes in one binary. The control plane (API server, scheduler,
  controllers, database) and the kubelet, which runs containers, share this
  one node.
- kubeconfig: the server's address plus a client certificate. The one k3s
  writes is a full admin.
- Replace: some changes can't be made in place, so Terraform destroys the
  resource and creates it again. The plan shows it as `-/+`.

## Warm-up (from phases 06 and 07)

- Two applies run at once without a lock. Which resource gets lost, and why?
- The state bucket is gone. The VM still runs. What does `plan` say, and what
  gets you back?
- Nomad has ACLs and workload identity too. In one sentence, why not Nomad?

## Runbook

Data safety rules that apply: read every plan for `destroy` before typing
`yes`, and delete things only as their own step. Any plan that touches
something other than the image and VM 120 is wrong: stop.

1. Fill the 3 blanks until the check below passes.
2. Pick the VM's address. The router's DHCP pool covers almost the whole LAN,
   so it could give the same address to a phone. In the router, end the pool
   below your server addresses, then pick a free one above the last container
   and check that nothing answers:

   ```sh
   ping -c 2 <vm-ip>   # must get no reply
   ```

3. Create the token, from the repo root. Use a normal terminal, not `!` in
   Claude Code, because it prints the secret:

   ```sh
   ssh <proxmox-host> 'bash -s' <terraform/proxmox/create-token.sh
   security add-generic-password -a terraform -s homelab-pve-token -w
   ```

   The first command prints `node=<name>`: you need it in step 4. The second
   one asks for a password. Paste one string made of both parts:
   `terraform@pve!provider=<value>`.
4. Fill in the private values:

   ```sh
   cd terraform/proxmox
   cp terraform.example.tfvars terraform.tfvars
   ```

   Edit it. `ssh_public_key` is the content of a `.pub` file in `~/.ssh`. For
   `dns_servers`, use the router, not Blocky (`variables.tf` says why).
5. Create the VM:

   ```sh
   aws login
   export PROXMOX_VE_API_TOKEN="$(security find-generic-password \
     -s homelab-pve-token -w)"
   terraform init -backend-config=../backend.local.hcl
   terraform apply   # 2 to add, 0 to change, 0 to destroy
   ssh -i ~/.ssh/<key> debian@"$(terraform output -raw vm_ip)" \
     cloud-init status --wait
   ```

   If the connection is refused, the VM is still booting: try again in a
   minute. `ssh` asks to trust the new host key: answer `yes`. The last line
   must say `status: done`. Exit code 0 is clean, 2 is done with warnings, 1
   is a failure.
6. Install k3s:

   ```sh
   brew install kubectl
   cd ../../ansible
   cp inventory.example.yml inventory.local.yml   # then edit it
   uvx --from ansible-core==2.22.1 ansible-playbook k3s.yml
   uvx --from ansible-core==2.22.1 ansible-playbook k3s.yml
   ```

   The second run must say `changed=0`.
7. Look at the cluster from the Mac:

   ```sh
   export KUBECONFIG=~/.kube/homelab.yaml
   kubectl get nodes -o wide      # Ready
   kubectl get pods -A            # only the extras you kept
   ```

8. Replace the VM. Nothing is stored in it yet, so this is the cheap moment:

   ```sh
   cd ../terraform/proxmox
   terraform apply -replace=proxmox_virtual_environment_vm.k3s
   ```

   The plan must say 1 to add, 0 to change, 1 to destroy, and the only
   resource is VM 120. A 403 here means the ACL from blank 1 is gone. Then:

   ```sh
   ssh-keygen -R "$(terraform output -raw vm_ip)"   # forget the old host key
   ssh -i ~/.ssh/<key> debian@"$(terraform output -raw vm_ip)" \
     cloud-init status --wait
   cd ../../ansible
   uvx --from ansible-core==2.22.1 ansible-playbook k3s.yml
   kubectl get nodes
   ```

9. Commit everything, including `.terraform.lock.hcl`. Check that neither
   private file is in `git status`. Open a PR and merge it when both checks
   pass.

## Check

```sh
# from the repo root; needs no server
cd terraform/proxmox
terraform init -backend=false   # only before step 5
terraform validate && terraform fmt -check -recursive .. && terraform test
cd ../../ansible
uvx --from ansible-core==2.22.1 ansible-playbook \
  -i inventory.example.yml --syntax-check k3s.yml
cd ..
# no output:
grep -rnF --include='*.tf' --include='*.sh' --include='k3s.yml' \
  -e '= ...' -e '=...' -e ': ...' terraform ansible
```

## Questions to answer

- The token leaks. What can someone do with it, and what can't they?
- You run `terraform apply` and the playbook again tomorrow. What does each
  one compare, and with what?
- The VM's disk is lost. What comes back from code, and what doesn't? What
  changes once apps store data in it?

## Done when

The check passes, `kubectl get nodes` from the Mac says `Ready`, it says so
again after the VM was replaced, the second playbook run said `changed=0`,
and the PR is merged.
