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

## SOPS operator access

The stable `sops` entry above manages `alias/lab/sops`; it is separate from the
DNSSEC signing key and Terraform state encryption. The key must already be
present in KMS and managed by this root before enabling SOPS use. Do not create
a duplicate key or change the KMS state to make the operator policy work.

Use the existing human administrator AWS CLI workflow (for example,
`AWS_PROFILE=admin` from the [bootstrap guide](../bootstrap/README.md)), never
a GitHub Actions role. First authenticate and retrieve the key ARN:

```sh
export AWS_PROFILE=admin
aws sts get-caller-identity
export SOPS_KEY_ARN="$(aws kms describe-key \
  --key-id alias/lab/sops --region eu-west-2 \
  --query 'KeyMetadata.Arn' --output text)"
printf '%s\n' "$SOPS_KEY_ARN"
```

The ARN is an identifier, not a secret. Have an administrator attach the
following inline policy to the dedicated human operator role that will use
SOPS. Replace `<SOPS_KEY_ARN>` with the exact ARN returned above and save the
JSON to a local policy file before applying it. This grants no role trust or
Terraform provisioning permissions; configure who can assume the role through
the separately reviewed human IAM workflow.

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Action": [
      "kms:DescribeKey",
      "kms:Encrypt",
      "kms:Decrypt"
    ],
    "Resource": "<SOPS_KEY_ARN>"
  }]
}
```

With the administrator profile authenticated, set `SOPS_OPERATOR_ROLE` to the
approved role name and `SOPS_POLICY_FILE` to the local JSON file path, then
attach the policy:

```sh
aws iam put-role-policy \
  --role-name "$SOPS_OPERATOR_ROLE" \
  --policy-name LabSopsKmsUse \
  --policy-document "file://$SOPS_POLICY_FILE"
```

Configure SOPS locally with the key ARN in `.sops.yaml` (the ARN may be
committed if a shared creation rule is desired):

```yaml
creation_rules:
  - path_regex: '.*\.sops\.ya?ml$'
    kms: <SOPS_KEY_ARN>
```

Verify encryption and decryption only with dummy data. Run with the human
operator role credentials, and do not enable shell tracing:

```sh
set +x
workdir="$(mktemp -d)"
chmod 700 "$workdir"
trap 'rm -rf "$workdir"' EXIT
printf 'kind: ConfigMap\ndata:\n  value: dummy-only\n' > "$workdir/plain.yaml"
sops --encrypt --kms "$SOPS_KEY_ARN" \
  --input-type yaml --output-type yaml "$workdir/plain.yaml" \
  > "$workdir/encrypted.sops.yaml"
sops --decrypt --input-type yaml --output-type yaml \
  "$workdir/encrypted.sops.yaml" > "$workdir/decrypted.yaml"
cmp --silent "$workdir/plain.yaml" "$workdir/decrypted.yaml"
printf 'Dummy SOPS round-trip passed\n'
```

Afterward, run a read-only KMS plan with the normal state-authorized Terraform
identity, not the SOPS operator policy:

```sh
terraform -chdir=kms plan -input=false -lock=false
```

Confirm it reports no changes and does not propose creating or replacing the
key. If the key is absent from state or the plan proposes changes, stop and
have the maintainer review state and the approved deployment process; do not
apply to work around the mismatch.

Automatic KMS rotation is enabled for this key. Rotation retains prior key
material for decrypting existing ciphertext, so normal rotation requires no
SOPS re-encryption. If operator access is lost, have an administrator restore
the narrowly scoped policy or role access; do not delete, disable, or recreate
the key. For suspected key compromise, coordinate a separately reviewed new
key and re-encryption plan, preserving access to existing ciphertext until
migration is verified. Never print real plaintext or ciphertext, or include
either in CI logs, tickets, or shell transcripts.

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
