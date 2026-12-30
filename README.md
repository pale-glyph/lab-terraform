# Dev Lab Infrastructure on AWS

This repository uses Terraform to manage AWS infrastructure for my development lab.
The first workload is public DNS for `paleglyph.com` on Amazon Route 53.
Contributors edit a YAML file and review the proposed DNS changes in GitHub Actions.
A push to `main` that matches the workflow filters generates and applies a fresh plan.

A human administrator runs bootstrap to provision the resources GitHub Actions needs
across the repository as new workloads are added. To prevent privilege escalation,
workflows cannot modify their own IAM roles, policies or OIDC trust settings.

| Project | Scope | Who runs it |
| --- | --- | --- |
| [DNS](dns/README.md) | Protected hosted zone and records defined in [config.yaml](dns/config.yaml) | GitHub Actions deploys records. An administrator manages zone settings. |
| [KMS](kms/README.md) | [Workload keys](bootstrap/workload-keys.yaml) and [aliases](kms/config.yaml) | An administrator provisions keys. GitHub Actions creates aliases. |
| [Bootstrap](bootstrap/README.md) | Shared resources for GitHub Actions, including OIDC trust, IAM roles and policies | A human administrator |

The [DNS workflow](.github/workflows/terraform-dns.yml) uses separate AWS roles for pull requests and deployments. Pull requests can preview changes with read-only access. Only the deployment role can write DNS records and update DNS state. Each project has its own state and lock in a shared S3 bucket.
