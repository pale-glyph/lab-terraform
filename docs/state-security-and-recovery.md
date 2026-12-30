# Terraform state bucket security and recovery

The Terraform roots use one existing, human-managed S3 bucket in `eu-west-2`.
This repository deliberately does not create, configure, or administer that
bucket. A maintainer must perform the checks below with an administrator
profile. Do not copy state contents into tickets, logs, or pull requests.

Set these variables locally without committing them:

```sh
export BUCKET='the-bucket-name-from-bootstrap/terraform.tf'
export ACCOUNT_ID='the-12-digit-aws-account-id'
export AWS_REGION='eu-west-2'
```

The state layout is:

| Root | State object | Lock object |
| --- | --- | --- |
| Bootstrap | `state/bootstrap` | `state/bootstrap.tflock` |
| DNS | `state/lab` | `state/lab.tflock` |
| KMS | `state/kms` | `state/kms.tflock` |
| Workload identity | `state/workload-identity` | `state/workload-identity.tflock` |

## Security checklist

Run the following read-only checks and retain the results in the maintainer's
restricted audit records, not in this repository.

- [ ] Public access is blocked at the account and bucket level.
- [ ] Object ownership is `BucketOwnerEnforced` and ACLs do not grant public
      or cross-account access.
- [ ] Default server-side encryption is enabled with the approved AWS KMS key
      (or approved S3-managed encryption), and the bucket policy requires
      encrypted transport and the approved encryption where applicable.
- [ ] Versioning is enabled. Do not enable lifecycle expiration that can remove
      all recoverable state versions without an approved backup policy.
- [ ] The bucket policy denies any request where `aws:SecureTransport` is
      `false`, does not allow public access, and grants only the intended
      human administrators and CI roles.
- [ ] CI roles can list the bucket only as required by the backend and cannot
      use that permission to read another root's objects.
- [ ] DNS plan can only read `state/lab` and its lock; DNS apply can read/write
      `state/lab` and create/delete only `state/lab.tflock`.
- [ ] KMS plan can only read `state/kms` and its lock; KMS apply can read/write
      `state/kms` and create/delete only `state/kms.tflock`.
- [ ] Workload-identity state and lock access is limited to authorized human
      administrators; no GitHub Actions role is configured for this root.
- [ ] Neither CI role can read, write, delete, or lock `state/bootstrap`.
- [ ] The bucket policy has no resource-based grant that broadens any of the
      preceding boundaries. Check explicit denies as well as allows.
- [ ] Human break-glass administrators retain access to the bucket, versions,
      policy, encryption key, and CloudTrail records independently of CI.

The current IAM policies intentionally grant both DNS and KMS roles
`s3:ListBucket` on the bucket, while object permissions are scoped to their
own state and lock objects. Treat bucket listing as metadata access, review
whether it is necessary, and use an explicit `s3:prefix` condition if the
backend and account policy permit narrowing it. Listing permission is not a
substitute for object isolation.

## Read-only AWS CLI verification

These commands inspect configuration only; they do not read object bodies.

```sh
aws s3control get-public-access-block --account-id "$ACCOUNT_ID" \
  --region "$AWS_REGION"
aws s3api get-public-access-block --bucket "$BUCKET" --region "$AWS_REGION"
aws s3api get-bucket-policy-status --bucket "$BUCKET" --region "$AWS_REGION"
aws s3api get-bucket-ownership-controls --bucket "$BUCKET" --region "$AWS_REGION"
aws s3api get-bucket-acl --bucket "$BUCKET" --region "$AWS_REGION"
aws s3api get-bucket-encryption --bucket "$BUCKET" --region "$AWS_REGION"
aws s3api get-bucket-versioning --bucket "$BUCKET" --region "$AWS_REGION"
aws s3api get-bucket-policy --bucket "$BUCKET" --region "$AWS_REGION"
aws s3api get-bucket-location --bucket "$BUCKET"
```

Check prefix separation and version availability without downloading state:

```sh
for prefix in state/bootstrap state/lab state/kms state/workload-identity; do
  aws s3api list-objects-v2 --bucket "$BUCKET" --prefix "$prefix" \
    --delimiter / --region "$AWS_REGION" --query \
    '{Objects: Contents[].Key, CommonPrefixes: CommonPrefixes[].Prefix}'
  aws s3api list-object-versions --bucket "$BUCKET" --prefix "$prefix" \
    --region "$AWS_REGION" --query \
    '{Versions: Versions[].{Key:Key,VersionId:VersionId,IsLatest:IsLatest},DeleteMarkers:DeleteMarkers[].{Key:Key,VersionId:VersionId}}'
done
```

Inspect the identity policies and the bucket resource policy for every
principal that can access the bucket. For customer-managed policies, retrieve
the default version and review its decoded document:

```sh
aws iam get-role-policy --role-name lab-terraform-dns-plan \
  --policy-name dns-terraform
aws iam get-role-policy --role-name lab-terraform-dns-apply \
  --policy-name dns-terraform
aws iam get-role-policy --role-name lab-terraform-kms-plan \
  --policy-name kms-terraform
aws iam get-role-policy --role-name lab-terraform-kms-apply \
  --policy-name kms-terraform
```

Also inspect attached and permission-boundary policies as applicable:

```sh
aws iam list-role-policies --role-name ROLE
aws iam list-attached-role-policies --role-name ROLE
aws iam get-role --role-name ROLE --query 'Role.PermissionsBoundary'
```

Compare all identity and bucket-policy allows with the object matrix above.
Remember that an identity allow and a bucket-policy allow are both relevant;
an explicit deny, SCP, permissions boundary, or KMS key policy can change the
effective result. Use IAM policy simulation with test ARNs where available,
then verify denied access with a controlled non-production principal. Never
test by downloading production state.

## Versioned backup and recovery

S3 versioning is the recovery mechanism. Before any recovery action, record
the root, state key, selected `VersionId`, UTC time, operator, and reason.
Never delete the current version or its delete marker as part of a drill.
The `.tflock` object is coordination metadata, not a backup of state.

List versions and inspect metadata only:

```sh
export KEY='state/lab'
aws s3api list-object-versions --bucket "$BUCKET" --prefix "$KEY" \
  --region "$AWS_REGION"
aws s3api head-object --bucket "$BUCKET" --key "$KEY" \
  --version-id VERSION_ID --region "$AWS_REGION"
```

For a recovery drill, use a separate recovery bucket in an isolated account
or prefix. The operator must have no path that can overwrite production:

```sh
export RECOVERY_BUCKET='separate-recovery-bucket'
export RECOVERY_KEY='drill/state-lab'
export VERSION_ID='selected-version-id'
aws s3api copy-object --copy-source \
  "$BUCKET/$KEY?versionId=$VERSION_ID" \
  --bucket "$RECOVERY_BUCKET" --key "$RECOVERY_KEY" --region "$AWS_REGION"
```

Do not restore the lock object. Pause all runs for the affected root, confirm
no apply or state migration is active, and coordinate with the maintainer
before any production recovery. A concurrent apply can create a newer state
version after the selected version and make a valid recovery look stale.
For an approved production restore, first preserve the current object version,
record its version ID, acquire the normal change lock, and copy the selected
version to the original key; S3 will create a new version rather than erase
history. This is not part of a drill and must not be automated by CI.

Verify a drill without applying infrastructure:

1. Configure a temporary backend for the recovery object and run
   `terraform init -reconfigure` in the matching root.
2. Run `terraform state pull` and `terraform show -json`; inspect only in the
   isolated environment and protect any generated files.
3. Confirm the expected resource addresses, serial/lineage, and provider
   metadata. Run `terraform plan -refresh=false` only if the isolated
   credentials cannot reach production; otherwise do not refresh.
4. Do not run `terraform apply`, `terraform destroy`, or a state push during a
   drill. Remove the temporary backend configuration and recovery copy after
   the audit retention period.

If no usable state version exists, do not guess or hand-edit state. Recreate
the root's configuration and use `terraform import` for each existing resource
after independently confirming its identity. Review the resulting plan
carefully; import is not a substitute for recovering dependencies, provider
metadata, or sensitive values. Keep the original root paused until the plan is
approved.

## Preserving human recovery authority

Keep the bucket, encryption key, CloudTrail data, and break-glass IAM
administration outside these Terraform roots and outside GitHub Actions.
Store emergency credentials separately, require MFA and dual review for policy,
version, or recovery changes, and test the recovery role periodically. Review
OIDC trust, CI role policies, bucket policy, KMS key policy, SCPs, and
permissions boundaries together. If CI or a state object is compromised,
disable the affected role or trust, preserve versions and logs, rotate any
exposed secrets, and recover using the isolated procedure above before
restoring service.
