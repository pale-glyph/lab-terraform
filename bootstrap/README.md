# Bootstrap GitHub Actions access

This project configures the AWS identity provider and IAM roles used by the
[DNS](../.github/workflows/terraform-dns.yml) and
[KMS](../.github/workflows/terraform-kms.yml) workflows. A human administrator
runs it initially and whenever trust or permissions change. GitHub Actions does
not run bootstrap.

## Access boundaries

Configure AWS GitHub OIDC with audience `sts.amazonaws.com` and set these
GitHub Actions environment variables to separate IAM role ARNs.

The workflow uses the DNS environment. Configure the repository OIDC subject
template with `use_default: false` and `include_claim_keys` in this order: `repo`,
`environment`, `event_name`, `ref`. This setting affects all workflows in the repository.
The subject prefix is `repo:pale-glyph@207222087/lab-terraform@1516845934:environment:DNS`.
KMS uses the same subject format with `environment:KMS`. The plan subject
does not distinguish fork PRs; see the root
[maintainer checklist](../README.md#maintainer-configuration-checklist) for
environment and repository controls.

| Variable | Trusted OIDC subject suffix | Route 53 access |
| --- | --- | --- |
| TF_PLAN_ROLE_ARN | `:event_name:pull_request:ref:refs/pull/*/merge` | Read only |
| TF_APPLY_ROLE_ARN | `:event_name:push:ref:refs/heads/main` | Read and manage DNS |

Both roles can list the bucket and read
`state/lab` and `state/lab.tflock`. Only the apply role can write state
and create or delete the lock. The workflow runs plans with `-lock=false`.

Both roles explicitly deny access to IAM resources, `state/bootstrap` and
`state/bootstrap.tflock`. Keep bucket policy grants to CI scoped to the DNS
objects above. The apply role can change records only in the existing public
zone that [main.tf](main.tf) looks up by name.

## Administrator setup

Use Terraform 1.10 or later within the 1.x series and an administrator profile
with permissions to manage IAM, read the hosted zone and access bootstrap state.
The account must have exactly one public `paleglyph.com` zone and the
human-managed bucket named in [terraform.tf](terraform.tf) must already exist.
Run these commands from the repository root.

```sh
export AWS_PROFILE=admin
terraform -chdir=bootstrap init
```

If the account already has the GitHub OIDC provider, import it after init
and review its existing audiences before applying, since other repositories
may share it.

```sh
terraform -chdir=bootstrap import aws_iam_openid_connect_provider.github arn:aws:iam::342321351656:oidc-provider/token.actions.githubusercontent.com
```

Review the proposed changes before approving the apply.

```sh
terraform -chdir=bootstrap apply
```

Copy the ARNs from `github_actions_variables` into the DNS environment and
those from `kms_github_actions_variables` into the KMS environment, using the
variable names above. Verify the new roles in both workflows before retiring
any previous CI roles.

## Monthly account budget

After applying bootstrap, open SNS in us-east-1, select the topic from
`budget_alert_topic_arn`, create an Email subscription and confirm the
message from AWS. The budget covers the entire account. It alerts above
$7.50 and $15 actual spend and when the forecast exceeds $15.

At $12 actual spend AWS Budgets sends an action notification and blocks
new keys through the KMS apply role for the rest of the month. Billing
data arrives late. Existing resources, DNS queries, logs and provisioning
by other principals can still incur charges above $15.

## DNS monitoring

Bootstrap sends public Route 53 queries to /aws/route53/paleglyph.com in
us-east-1 with seven-day retention. After applying, subscribe the alert
recipient to the SNS topic from `dnssec_alert_topic_arn` in us-east-1.
Confirm email subscriptions to receive DNSSEC internal failure and signing
key action alerts.
