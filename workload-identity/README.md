# Kubernetes workload identity

This root declares individual IAM roles for Kubernetes service accounts using
the K3s issuer `https://oidc.paleglyph.com`. It is intentionally scaffolded
with no roles until the issuer, administrator-owned permission boundary, and
live authorization checks are approved. It does not create an OIDC provider,
the boundary, a publisher, GitHub trust, or CI roles. The first SOPS workload
is tracked separately; this empty configuration does not claim that federation
works.

## Trust and policy limits

Every role has path `/lab/workloads/`, a stable `lab-wi-<logical-name>` name,
the fixed boundary
`arn:aws:iam::342321351656:policy/lab/workloads/approved-workload-boundary`,
and a one-hour maximum session. Trust is generated, not configurable: only
the `oidc.paleglyph.com` provider, `aud=sts.amazonaws.com`, and the exact
`system:serviceaccount:<namespace>:<service-account>` subject are accepted.
Wildcards and alternate principals cannot be expressed in the configuration.

The only permission template is `kms-decrypt`, scoped to one resolved
`alias/lab/<key>` per entry and granting only `kms:Decrypt` on that key ARN.
There is no arbitrary policy JSON, general action/resource input, policy
attachment, or role-passing feature. Adding another permission template
requires a reviewed code change, tests for the precise allowed scope and
negative cases, and human-admin approval; a YAML change alone cannot add
permissions.

This schema and the boundary are not an authorization boundary for IAM
administration. IAM does not provide a dependable condition that lets a
delegated principal write role trust and inline policies only when their
complete submitted documents match this repository's approved configuration.
A boundary limits a role session's permissions; it does not prevent an
administrator of that role from changing who can assume it. Role paths and
mutable tags do not solve that problem. Therefore **there is no CI plan, apply,
or drift role and no credentialed IAM workflow**. The workflow performs only
credential-free static checks. A human administrator must review and run all
AWS-backed plans and applies. Do not add a broad IAM role as a workaround.

Before any production use, an authorized administrator must:

1. Verify the exact issuer URL, TLS endpoint, discovery document `issuer`,
   advertised JWKS URL, and reachable JWKS keys from the published metadata.
   The issuer-hosting and metadata-publication dependencies must be complete.
2. Separately register and verify the IAM OIDC provider with URL
   `https://oidc.paleglyph.com` and client ID `sts.amazonaws.com`. Keep it
   separate from GitHub OIDC. Do not register it from this root or an Actions
   job.
3. Create and retain exclusive administrative control of the fixed boundary
   ARN above. Review its policy ceiling and prove workload roles cannot change
   or remove it. Confirm the role-creation path fails closed if the boundary
   is missing or differs.
4. Configure and review the exact key policy/access grant for each workload.
   Do not rely on an IAM role policy alone to grant KMS access.
5. In an isolated non-production account, verify the allowed exact issuer,
   audience, subject and key action, then verify denials for wrong issuer,
   subject, audience, another key, broader KMS actions, boundary removal or
   substitution, arbitrary trust principals, policy attachment, role passing,
   unrelated roles, state prefixes, and bootstrap/CI/admin/provider/publisher
   identities. Use IAM simulation where meaningful and controlled live
   assume-role/action attempts for the final evidence.
6. Record the test principal, account, policies, simulator limitations, results,
   reviewer, and approval in the administrator's restricted audit records.
   Simulation does not prove effective live authorization; inspect identity
   policies, resource policies, boundary, SCPs, and bucket policy together.

Until that review is complete, use an administrator-controlled isolated apply
process. Do not configure production workflow credentials or claim federation
is operational. Repository and workflow checks are not a substitute for live
authorization tests or maintainer-enforced branch/environment controls.

## Configuration

Edit [`config.yaml`](config.yaml):

```yaml
roles:
  flux-sops:
    description: Flux secret decryption
    namespace: flux-system
    service_account: sops-decryptor
    permissions:
      - type: kms-decrypt
        key: sops
```

The committed config remains `roles: {}` until the separate workload change
has been reviewed. Role names use lowercase letters, digits, and hyphens and
are limited to 48 characters. Namespace and service-account names are
lowercase DNS labels (up to 63 characters). A service-account identity may
appear only once. Permission objects must contain exactly `type` and `key`;
only `kms-decrypt` is recognized. The key field names an existing
`alias/lab/<key>` alias, not an arbitrary ARN. Terraform rejects malformed
fields, wildcards, duplicate identities/permissions, unknown templates, and
keys outside the fixed alias namespace.

Outputs map logical names to role ARNs and exact Kubernetes subjects. Keep
logical names stable after deployment. To change a subject, update the
service account and role trust together under human review, migrate consumers,
verify the new identity, then revoke the old identity. Never copy a role ARN
into an unreviewed manifest or a public issue.

## State and human-admin operation

The root uses the existing human-managed S3 bucket and independent state
`state/workload-identity` with lock `state/workload-identity.tflock`. Only
authorized workload-identity administrators may access these objects; this
root must not read or write bootstrap, DNS, KMS, or other workload state.
The backend bucket is not created here. Confirm bucket policy, encryption,
versioning, object versions, and break-glass recovery before use. See the
[state security and recovery guide](../docs/state-security-and-recovery.md).

Run from the repository root with Terraform 1.10 or later in the 1.x series:

```sh
terraform -chdir=workload-identity fmt -check -recursive
terraform -chdir=workload-identity init -backend=false -lockfile=readonly
terraform -chdir=workload-identity validate
terraform -chdir=workload-identity test
```

These are offline checks with a mocked AWS provider and do not prove live
authorization. For an approved deployment, an administrator must use a
verified, short-lived human session, review the exact configuration and plan,
and keep the plan output restricted:

```sh
terraform -chdir=workload-identity init -input=false -lockfile=readonly
terraform -chdir=workload-identity plan -input=false -lock=false
```

For a deployment, retain the saved plan outside the repository in a protected
operator directory, have an independent administrator review it, and apply
that exact plan with normal S3 locking:

```sh
terraform -chdir=workload-identity plan -input=false -lock=false \
  -out="$HOME/secure/workload-identity.tfplan"
# Obtain the required independent human approval before applying.
terraform -chdir=workload-identity apply -input=false -lock-timeout=5m \
  "$HOME/secure/workload-identity.tfplan"
```

Never apply from GitHub Actions. The scheduled workflow reruns
static/offline validation only; it is not an AWS drift check. An administrator
may run a read-only plan manually to check drift.

## Lifecycle, rollback, and recovery

- **Create:** verify issuer and boundary readiness, review the new exact
  subject/key mapping, plan, obtain independent approval, apply as an
  administrator, then test the exact workload token and only the intended
  key operation in isolation before enabling a workload.
- **Update:** review trust and permission diffs separately. Minimize session
  duration and key access. A trust change can redirect role access; pause the
  workload and validate both old and new identity behavior before rollout.
- **Revoke/decommission:** stop the workload, remove the role mapping and
  apply as an administrator, then revoke obsolete Kubernetes tokens and
  remove the role's key grant only after confirming no consumers remain.
  Preserve audit records and state versions; do not hand-edit state.
- **Rollback:** pause consumers, use a reviewed Terraform plan to restore the
  prior approved configuration, and apply with the human administrator. If
  state must be recovered, follow the isolated versioned recovery procedure
  in the state guide. Do not restore or edit a production state object during
  a drill.
- **Migration:** this root starts with an empty role map and a new state key.
  No role is migrated automatically. For any future import or state move,
  independently verify the AWS role ARN and boundary, back up state, pause
  writers, and perform a reviewed human-operated migration before planning.

The sample fixture tests only Terraform's generated exact trust and scoped
permission document using provider mocks. They do not model AWS's complete
authorization evaluation, token validation, issuer hosting, IAM boundaries,
SCPs, state bucket policy, or live deny behavior.
