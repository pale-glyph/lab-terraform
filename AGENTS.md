# Repository guidance

## Terraform projects

- Run Terraform from the repository root with `terraform -chdir=bootstrap`, `terraform -chdir=dns` or `terraform -chdir=kms`.
- Keep GitHub OIDC trust, IAM roles and CI permissions in `bootstrap/`. A human administrator runs this project. Keep it out of GitHub Actions.
- Use the existing human-managed S3 bucket. Keep bootstrap state at `state/bootstrap`, DNS at `state/lab` and KMS at `state/kms`, each with its own `.tflock` object.
- Edit DNS records in `dns/config.yaml` and KMS keys in `kms/config.yaml`. Preserve the hosted zone and KMS key destruction protections.

## GitHub Actions

- Restrict DNS and KMS plan roles to pull requests and apply roles to pushes to main using the OIDC subjects in `bootstrap/main.tf` and `bootstrap/kms.tf`.
- Keep plan roles read-only for their workload, state and lock. Run pull request plans with `-lock=false`. Limit apply writes to the workload, its state and lock; only apply may delete its lock.
- Limit DNS apply writes to records in the existing hosted zone.
- Keep all CI roles denied access to IAM resources and bootstrap state and lock objects.
- Treat PR workflows and their fork conditions as untrusted, not as authorization boundaries. Follow the [maintainer configuration checklist](README.md#maintainer-configuration-checklist) for branch protection, required checks, environments, fork restrictions and OIDC verification. Do not change live settings or trust without approval.

## Verification

For each changed Terraform project, run the following commands, replacing
`dns` with `bootstrap` or `kms` when appropriate.

```sh
terraform -chdir=dns fmt -check
terraform -chdir=dns init -backend=false -lockfile=readonly
terraform -chdir=dns validate
```

Keep credentials, state, saved plans and local Terraform directories out of Git.
Commit the provider lock file when intentionally changing provider versions.
