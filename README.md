# lab-terraform
Terraform for Dev Lab

## GitHub Actions

Same-repository pull requests targeting main show the DNS plan in the Actions log.
Every push to main, including a merge, creates and applies a fresh plan.
Require pull requests on main to restrict deployment to merges.

Configure AWS GitHub OIDC with audience `sts.amazonaws.com` and set these
GitHub Actions repository variables to separate IAM role ARNs.

| Variable | Trusted OIDC subject | Route 53 access |
| --- | --- | --- |
| TF_PLAN_ROLE_ARN | `repo:OWNER/lab-terraform:pull_request` | Read only |
| TF_APPLY_ROLE_ARN | `repo:OWNER/lab-terraform:ref:refs/heads/main` | Read and manage DNS |

Replace OWNER with the GitHub owner. Both roles need bucket listing, read
access to S3 state at `state/lab`, and read, write and delete access to
`state/lab.tflock` in the bucket configured in dns/terraform.tf. Give the
apply role write access to the state object as well.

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
