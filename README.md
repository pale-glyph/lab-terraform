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
