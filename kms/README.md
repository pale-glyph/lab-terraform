# AWS KMS keys

This root manages symmetric KMS keys and aliases in `eu-west-2`. It does not
manage the DNSSEC signing key, which belongs to [bootstrap](../bootstrap/README.md).
The KMS state and lock are `state/kms` and `state/kms.tflock` in the existing
human-managed bucket.

## Configure keys

Edit [`config.yaml`](config.yaml). Each key is defined by a stable map name and
a description; the map name becomes the suffix of its `alias/lab/` alias:

```yaml
keys:
  backups:
    description: Lab backup encryption
```

The root enables key rotation and applies a 30-day deletion window. Its
`prevent_destroy` lifecycle rule blocks key destruction. Keep map names stable
when changing descriptions. Do not remove the protection as routine
maintenance.

The configured key policy delegates permissions to the AWS account through
its root principal. The CI role can create the configured keys and manage
their Terraform metadata, but does not receive cryptographic-use permissions.
The apply role can also add the `ManagedBy` tag to an untagged existing key;
the tag alone does not establish that a key belongs to this Terraform state.
Review plans carefully and ensure no existing key is being brought into scope
unintentionally. An administrator manages consumer permissions; review key
policies and grants before enabling access to a consumer.

## Validate and deploy

Run local checks from the repository root with Terraform 1.10 or later within
the 1.x series:

```sh
terraform -chdir=kms fmt -check
terraform -chdir=kms init -backend=false -lockfile=readonly
terraform -chdir=kms validate
```

Before relying on the workflow, an administrator must configure the KMS GitHub
environment and its `TF_PLAN_ROLE_ARN`, `TF_DRIFT_ROLE_ARN`, and
`TF_APPLY_ROLE_ARN` from
`kms_github_actions_variables` in the bootstrap output. The
[KMS workflow](../.github/workflows/terraform-kms.yml) runs Checkov and
Terraform validation for matching changes. Same-repository PRs receive a
read-only plan with `-lock=false`; matching pushes to `main` generate and apply
a fresh plan. It also checks for drift weekly on `main` using a separate
read-only role. Fork PRs skip the Terraform job. The workflow and
role-selection condition are not a substitute for the human-configured
protections in the [repository governance guide](../docs/repository-governance.md).

## Troubleshooting

- For YAML or Terraform validation errors, check the `keys` mapping and each
  key's `description`, then run the local checks above.
- Review the PR plan before merge to confirm the expected aliases and keys are
  proposed. Do not remove `prevent_destroy` to make a destructive plan pass.
- If CI cannot assume a role or access state, have an administrator verify the
  KMS environment role variables, OIDC trust, and scoped state permissions in
  the [bootstrap guide](../bootstrap/README.md). Do not broaden CI permissions
  as a workaround.
