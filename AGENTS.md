# Repository guidance

## Terraform projects

- Run Terraform from the repository root with `terraform -chdir=bootstrap` or `terraform -chdir=dns`.
- Keep GitHub OIDC trust, IAM roles and CI permissions in `bootstrap/`. A human administrator runs this project. Keep it out of GitHub Actions.
- Use the existing human-managed S3 bucket. Keep bootstrap state at `state/bootstrap` and DNS state at `state/lab`, each with its own `.tflock` object.
- Edit DNS records in `dns/config.yaml`. Preserve the hosted zone's destruction protection.

## GitHub Actions

- Restrict the plan role to pull requests and the apply role to pushes to main using the exact OIDC subjects in `bootstrap/main.tf`.
- Keep the plan role read-only for DNS records, DNS state and the DNS lock. Run pull request plans with `-lock=false`.
- Limit apply writes to records in the existing zone, DNS state and its lock. Only the apply role may delete the DNS lock.
- Keep both CI roles denied access to IAM resources and bootstrap state and lock objects.

## Verification

For each changed Terraform project, run the following commands, replacing
`dns` with `bootstrap` when appropriate.

```sh
terraform -chdir=dns fmt -check
terraform -chdir=dns init -backend=false -lockfile=readonly
terraform -chdir=dns validate
```

Keep credentials, state, saved plans and local Terraform directories out of Git.
Commit the provider lock file when intentionally changing provider versions.
