# lab-terraform
Terraform for Dev Lab

## GitHub Actions

Same-repository pull requests targeting main show the DNS plan in the Actions log.
Every push to main, including a merge, creates and applies a fresh plan.
Require pull requests on main to restrict deployment to merges.

Configure AWS GitHub OIDC with audience `sts.amazonaws.com` and set these
GitHub Actions repository variables to separate IAM role ARNs.

The workflow uses the DNS environment. Configure the repository OIDC subject
template with `use_default: false` and `include_claim_keys` in this order: `repo`,
`environment`, `event_name`, `ref`. This setting affects all workflows in the repository.
The subject prefix is `repo:pale-glyph@207222087/lab-terraform@1516845934:environment:DNS`.

| Variable | Trusted OIDC subject suffix | Route 53 access |
| --- | --- | --- |
| TF_PLAN_ROLE_ARN | `:event_name:pull_request:ref:refs/pull/*/merge` | Read only |
| TF_APPLY_ROLE_ARN | `:event_name:push:ref:refs/heads/main` | Read and manage DNS |

Both roles can list the bucket and read
`state/lab` and `state/lab.tflock`. Only the apply role can write state
and create or delete the lock. The workflow runs plans with `-lock=false`.

## Bootstrap

Run this once and for subsequent IAM changes using the human administrator
profile with root-level permissions. The S3 bucket must already exist and
the account must have a unique public paleglyph.com zone. Bootstrap uses
state/bootstrap in the same bucket. Keep bucket policy grants to CI scoped
to the DNS objects described above.

```sh
export AWS_PROFILE=admin
terraform -chdir=bootstrap init
terraform -chdir=bootstrap apply
```

If the account already has the GitHub OIDC provider, import it after init
and review its existing audiences before applying, since other repositories
may share it.

```sh
terraform -chdir=bootstrap import aws_iam_openid_connect_provider.github arn:aws:iam::342321351656:oidc-provider/token.actions.githubusercontent.com
```

Copy the two github_actions_variables output values into the repository's
Actions variables. Retire any previous CI roles after switching. Both roles
explicitly deny access to IAM resources and the bootstrap state and lock.
The apply role can change records only in the existing zone. Run hosted
zone configuration changes as an administrator.
