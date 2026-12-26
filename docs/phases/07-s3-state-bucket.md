# 07: S3 state bucket and ADR-0002

- Plan phase: 2 (Terraform + k3s + Flux, first part)
- Tags: TF

## Goal

Create the S3 bucket that will hold the Terraform state of every later
stack, move this stack's own state into it, and see the lock and drift
detection work. Record the decision in ADR-0002.

## Context

- First Terraform in this repo. Nothing here touches the Proxmox server.
- Terraform 1.16 is installed. The AWS CLI signs in with `aws login`,
  which gives a session that expires. Terraform reads the same session.
- The bucket name isn't a secret, but it stays out of the repo, like all
  real names. Two gitignored files hold it: `terraform.tfvars` and
  `backend.local.hcl`.
- Phase 08 adds `terraform/proxmox`, which stores its state in the same
  bucket.

## For the tutor

The blanks are choices, not syntax tests. Each comment holds everything
needed to answer. If the user has the right idea but not the spelling,
give the spelling. Spend the time on why. Don't send them to read docs.

## Files

- `terraform/bootstrap/`: 4 `...` blanks.
  - `versions.tf`: which provider releases are allowed
  - `backend.tf`: where in the bucket this state lives
  - `main.tf`: which bucket versioning applies to; how long old state
    versions are kept
- `terraform/bootstrap/tests/`: a test that runs without AWS.
- `docs/adr/0002-terraform-state-in-s3.md`: 2 `...` blanks, a short
  Decision and one table cell. The tutor critiques, never writes them.

## Concepts

- Terraform compares three things: the code (what you want), the state
  (what it created last time, with IDs) and the real resources (read
  through the API on every `plan`). A plan is the list of changes that
  makes reality match the code.
- Drift: someone changed the real resource. `plan` shows it because it
  reads reality again. The state file alone notices nothing.
- State is not a backup. It maps `aws_s3_bucket.state` to a real bucket.
  Lose it and the bucket still exists, but Terraform wants to create it
  again.
- References make the dependency graph. `aws_vpc.main.id` inside a subnet
  means "create the VPC (a private network) first". Like awaiting a
  promise because you need its value, not because of line order.
- Backend: where state is stored. Local file by default, S3 here.
- Bootstrap problem: the bucket must exist before state can live in it,
  so the first apply uses a local file and `-migrate-state` moves it.
- Lock: two applies at the same time would overwrite each other's state.
  The lock is a small object that only one of them can create.

## Warm-up (left over from phase 06)

- The USB disk didn't mount, but its folder exists on the root disk. The
  container starts and writes. Where do the bytes go, and what fills up?
- And if the folder doesn't exist?
- An unprivileged container sees a restored file owned by host root. Who
  owns it from the inside, and can the service write to it?
- Nomad has ACLs and workload identity too. In one sentence, why not
  Nomad?

## Runbook

All on the Mac. You run the AWS commands; the tutor doesn't.

1. Fill the 4 Terraform blanks until the check below passes.
2. Sign in and check that this is your own AWS account:

   ```sh
   aws login
   aws sts get-caller-identity
   ```

3. Pick a bucket name and put it in both private files:

   ```sh
   cd terraform/bootstrap
   BUCKET="homelab-tfstate-$(openssl rand -hex 4)"; echo "$BUCKET"
   echo "state_bucket = \"$BUCKET\"" >terraform.tfvars
   printf 'bucket = "%s"\nregion = "eu-north-1"\n' "$BUCKET" \
     >../backend.local.hcl
   git status --short   # neither file may show up
   ```

4. First apply, with a temporary override that keeps the state local:

   ```sh
   printf 'terraform {\n  backend "local" {}\n}\n' >local_override.tf
   terraform init -reconfigure
   terraform apply
   ```

   Read the plan before typing `yes`: 4 to add, 0 to change, 0 to
   destroy.
5. Move the state into the bucket:

   ```sh
   rm local_override.tf
   terraform init -migrate-state -backend-config=../backend.local.hcl
   terraform plan                      # must say "No changes"
   aws s3 ls "s3://$BUCKET" --recursive
   ```

   `init` asks whether to copy the existing state: answer `yes`. With
   `no`, the bucket starts with an empty state.
   Only after "No changes" and a listed state file, delete the local
   leftovers: `rm -f terraform.tfstate terraform.tfstate.backup`.
6. See the lock. Add `stack = "bootstrap"` under `project` in
   `versions.tf`, then use two terminals in this folder:
   - A: `terraform apply`, and leave it waiting at the question.
   - B: `terraform plan`. It must fail to get the lock. Read who holds
     it and since when (it shows your username and hostname, so keep it
     out of the PR).
   - A: check that the plan has 0 to destroy, then answer `yes`.
     B: run the plan again. It works now.
7. See drift. Change the bucket's tags behind Terraform's back. In a new
   terminal, first run `BUCKET="$(terraform output -raw state_bucket)"`.

   ```sh
   aws s3api put-bucket-tagging --bucket "$BUCKET" \
     --tagging 'TagSet=[{Key=project,Value=oops}]'
   terraform plan    # what does it want to do, and why?
   terraform apply
   ```

8. See the old versions:

   ```sh
   aws s3api list-object-versions --bucket "$BUCKET" \
     --query 'Versions[].[Key,LastModified,IsLatest]' --output table
   ```

   The `.tflock` rows are old locks. In a versioned bucket a normal
   delete only hides an object, and the lifecycle rule removes it later.

9. Fill the 2 ADR blanks, set its status to accepted, and commit
   everything, including `.terraform.lock.hcl`. Open a PR and merge it
   when both checks pass.

If an apply is killed and the lock stays behind, make sure nothing else
is running, then `terraform force-unlock <ID from the error>`.

## Check

```sh
# from the repo root; needs no AWS account
cd terraform/bootstrap
terraform init -backend=false   # only before step 4
terraform validate && terraform fmt -check -recursive .. && terraform test
cd ../..
grep -rnF --include='*.tf' '...' terraform             # no output
grep -nF '...' docs/adr/0002-terraform-state-in-s3.md  # no output
```

## Questions to answer

- Someone changes a setting by hand on the server. What notices: the
  code, the state file or `plan`? How?
- The bucket is deleted. What happens to the resources it described, and
  how do you get back to a clean plan?
- What breaks if two stacks use the same `key`?
- Two applies run at once without a lock. What goes wrong?
- The bucket is encrypted. Who can still read the secrets in the state?
- Why isn't `prevent_destroy` enough to protect data?

## Done when

The check passes, the state is in the bucket and `terraform plan` says
"No changes", you saw one run blocked by the lock and one drift repaired,
ADR-0002 is accepted, and the PR is merged.
