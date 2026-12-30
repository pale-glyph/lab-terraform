# Dev Lab Infrastructure on AWS

This repository uses Terraform to manage development-lab infrastructure. Its
first workload is public DNS for `paleglyph.com`; it also provisions workload
AWS KMS keys.

## Architecture and ownership

| Root | Manages | Owner and deployment |
| --- | --- | --- |
| [DNS](dns/README.md) | Records in the existing protected Route 53 zone | GitHub Actions deploys records; an administrator manages zone settings and DNSSEC. |
| [KMS](kms/README.md) | Symmetric keys and aliases in `eu-west-2` | GitHub Actions manages configured keys; an administrator manages consumer access. |
| [Bootstrap](bootstrap/README.md) | GitHub OIDC provider, CI roles and policies, DNSSEC, monitoring, and budget alerts | Human administrator only; never run by CI. |

DNS and KMS use separate state and lock objects in the existing,
human-managed S3 bucket. Bootstrap has its own state in that bucket. CI roles
are restricted to their workload and cannot administer IAM or bootstrap state.
See [state security and recovery](docs/state-security-and-recovery.md) for the
bucket ownership, access boundaries, and recovery procedures.

## Getting started

Choose a Terraform root and follow its guide to edit configuration, validate
changes, and review or deploy them:

| Guide | Configuration |
| --- | --- |
| [DNS](dns/README.md) | [`dns/config.yaml`](dns/config.yaml) |
| [KMS](kms/README.md) | [`kms/config.yaml`](kms/config.yaml) |
| [Bootstrap](bootstrap/README.md) | Human-operated AWS identity and access setup |

Before relying on repository controls, review the
[repository governance guide](docs/repository-governance.md). It documents
maintainer-configured protections and required-check limitations; these are
not all implemented by repository code.

## Documentation

- [Repository governance and maintainer configuration](docs/repository-governance.md)
- [Terraform state security and recovery](docs/state-security-and-recovery.md)
- [Bootstrap setup, monitoring, budget, and DNSSEC operations](bootstrap/README.md)
- [DNS configuration and deployment](dns/README.md)
- [KMS configuration and deployment](kms/README.md)
