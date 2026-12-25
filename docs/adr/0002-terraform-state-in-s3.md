# 0002: Terraform with state in S3

- Status: accepted
- Date: 2026-12-23

## Context

The Proxmox host was set up by hand. The setup is described in a private
document that was wrong for months before anyone noticed. ADR-0001 adds a VM,
which should be created from code instead.

Terraform records what it created in a state file. State holds secrets in plain
text, and this repo is public, so it can't be in git. Without it, Terraform no
longer knows which real resources belong to the code.

Constraints: one maintainer, one Mac, close to no budget. CI may need to read
the state later.

## Decision

<!-- TODO(you) [TF]: two or three sentences in your own words: which tool
     manages the Proxmox host, where its state lives, and what stops two runs
     from writing at once. The Proxmox provider is `bpg/proxmox`. -->

Terraform manages the Proxmox host, its state lives in S3 and two runs can't
write at the same time because of the terraform lock on the actual state file,
`*.tfstate.tflock`. The proxmox provider is `bpg/proxmox`.

## Alternatives considered

| Option                                  | Why not                                                                                                                      |
| --------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| Keep `pct`/`qm` commands and a document | nothing compares the document with the server                                                                                |
| Ansible for everything                  | good at configuring a machine, but it keeps no state, so it can't tell what was removed from the code                        |
| `telmate/proxmox` provider              | only release candidates since its last stable release in March 2023, and no host directory mappings, which `bpg/proxmox` has |
| S3 with a DynamoDB lock table           | the older way to lock, now deprecated; S3 can do it alone, with one resource less                                            |
| HCP Terraform                           | hosted state and locking, but one more account, and S3 is useful AWS practice                                                |

<!-- TODO(you) [TF]: replace the dots with the reason that matters most to you.
     Think about the Mac dying, and about CI. -->

| Option                      | Why not                                                                                                                          |
| --------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| Local state file on the Mac | Because a local state is not easily accessible by the CI pipeline and it needs to be persistent in case of hardware malfunctions |

## Consequences

- Changes become a `plan` that can be read before anything happens, and drift
  shows up in that plan.
- The bucket can't be created by the stacks that depend on it. A small
  `terraform/bootstrap` stack creates it, with local state for the first apply.
- Anyone who can read the bucket can read the secrets in the state.
- If the state is lost, the servers keep running, but every resource has to be
  imported again.
- Costs a few cents a month.
