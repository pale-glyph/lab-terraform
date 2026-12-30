# Dev Lab Infrastructure on AWS

This repository uses Terraform to manage development-lab infrastructure. Its
first workload is public DNS for `paleglyph.com`; it also provisions workload
AWS KMS keys.

## Architecture and ownership

| Root | Manages | Owner and deployment |
| --- | --- | --- |
| [DNS](dns/README.md) | Records in the existing protected Route 53 zone | GitHub Actions deploys records; an administrator manages zone settings and DNSSEC. |
| [KMS](kms/README.md) | Symmetric keys and aliases in `eu-west-2` | GitHub Actions manages configured keys; an administrator manages consumer access. |
| [Bootstrap](bootstrap/README.md) | GitHub OIDC provider, CI roles and policies, DNSSEC, monitoring, and budget alerts | Human administrator only; never run by CI. |

DNS and KMS use separate state and lock objects in the existing,
human-managed S3 bucket. Bootstrap has its own state in that bucket. CI roles
are restricted to their workload and cannot administer IAM or bootstrap state.
See [state security and recovery](docs/state-security-and-recovery.md) for the
bucket ownership, access boundaries, and recovery procedures.

## Getting started

Choose a Terraform root and follow its guide to edit configuration, validate
changes, and review or deploy them:

<<<<<<< HEAD
```sh
terraform -chdir=dns fmt -check -recursive
terraform -chdir=dns init -backend=false -lockfile=readonly
terraform -chdir=dns validate
```

Replace `dns` with the changed root. These checks do not access remote state or
apply changes. For bootstrap, an administrator runs them locally; CI never
executes Terraform against bootstrap. Do not commit credentials, state, saved
plans or `.terraform` directories; commit provider lock files only when
intentionally changing provider versions.

The [Quality workflow](.github/workflows/quality.yml) runs on every PR, including
forks, and on pushes to `main`. Without AWS credentials or an OIDC token, it
checks formatting recursively, runs TFLint's bundled Terraform rules, and
initializes and validates DNS and KMS with their committed provider locks and
backends disabled. TFLint complements Checkov with Terraform-language and
maintenance checks rather than adding another cloud-security ruleset.

Gitleaks scans the checked-out tree and the full history reachable from the
checked-out commit, not just the PR diff. Findings are redacted in logs and no
report artifact is uploaded. Treat any real finding, including a historical
one, as compromised: revoke or rotate the credential and remove it from the
current tree. Coordinate any history cleanup separately; rewriting history alone
does not revoke a credential. For a confirmed false positive or a remediated
historical finding that still blocks the scan, review a narrowly scoped
fingerprint in `.gitleaksignore` with a rationale; do not commit secret values
or an unredacted baseline. Inline `gitleaks:allow` comments are ignored by CI.
=======
| Guide | Configuration |
| --- | --- |
| [DNS](dns/README.md) | [`dns/config.yaml`](dns/config.yaml) |
| [KMS](kms/README.md) | [`kms/config.yaml`](kms/config.yaml) |
| [Bootstrap](bootstrap/README.md) | Human-operated AWS identity and access setup |

Before relying on repository controls, review the
[repository governance guide](docs/repository-governance.md). It documents
maintainer-configured protections and required-check limitations; these are
not all implemented by repository code.
>>>>>>> origin/main

## Documentation

<<<<<<< HEAD
These are **human configuration and verification tasks**, not guarantees supplied
by this repository. Do not change live GitHub settings or AWS trust without
approval. GitHub feature availability and bypass semantics depend on the plan
and ruleset; verify them before relying on them.

### Ownership and `main`

- [ ] Confirm `rossgsy` retains repository write access or higher. After merging
  the CODEOWNERS change, check GitHub's CODEOWNERS errors endpoint for the
  `main` ref and confirm a test PR changing an owned file requests the owner.
  CODEOWNERS alone does not enforce approval.
- [ ] Protect `main` against direct pushes, force pushes and deletion, including
  administrators; require PRs, code-owner review, at least one independent
  approval, dismissal of stale approvals on new commits, and resolution of
  review conversations. Protect CODEOWNERS, workflow files and bootstrap
  changes under the same review requirements.
- [ ] A PR author cannot approve their own PR. Prefer a second authorized
  reviewer. If a solo maintainer cannot meet the approval rule, explicitly
  approve and audit a narrowly scoped **PR-only** bypass for that maintainer,
  if supported; it must not allow direct pushes, disable required checks, or
  bypass environment protections. Verify actual ruleset behavior with test PRs.
  If the platform cannot enforce that scope, do not claim it can: obtain an
  independent reviewer or separately approve a documented exception.

### Required checks

- [ ] Require a stable, always-reported PR gate from a trusted GitHub App or
  independently enforced required workflow whose definition and status cannot
  be changed or impersonated by the PR. Bind the required check to its expected
  source where supported. This gate is **not implemented in this repository**.
  Until it is configured and tested, manually review the applicable results
  and do not treat the current workflows as an equivalent fail-closed gate.
- [ ] The gate must evaluate the current PR head/merge commit and relevant
  changed paths, including renames and workflow changes, and fail closed for
  missing, pending, cancelled, failed or unexpectedly skipped checks. Require
  successful `Security` / `zizmor` and `Quality` / `terraform` and `secrets`
  on every PR; for applicable DNS or KMS changes require the corresponding
  workflow's `checkov` and `terraform` jobs, including a successful plan.
  Identify checks by workflow and source, not just job name: multiple
  workflows use `terraform` and both Terraform workflows use `checkov`.
  The gate must also ensure the checks actually ran under trusted definitions:
  PR-modified workflows can report success without performing the checks.
  Run checks from independently enforced trusted definitions, or fail closed
  when their integrity cannot be established. Require human validation and
  review of bootstrap changes.
- [ ] Account for the actual filters: DNS and KMS workflows run for their
  respective root except README-only changes, or their own workflow file;
  Security and Quality run on every PR. A workflow skipped by a path filter can
  leave a required check pending, while a skipped job can be treated as successful.
  An intentionally inapplicable check may pass only after the trusted gate
  establishes it is inapplicable; fork PRs affecting DNS or KMS must not pass
  merely because their Terraform job was skipped. After trusted review, a
  maintainer may reproduce the change on a same-repository branch and obtain
  the required checks and plan there. Do not run untrusted fork workflows with
  privileged credentials.
- [ ] Exercise the gate on unrelated, DNS, KMS, workflow-only and fork PRs,
  plus failing, cancelled, missing and skipped jobs; verify only a genuinely
  inapplicable check passes without running and applicable failures block merge.

### Environments, forks and AWS trust

- [ ] Restrict who can create branches, change workflows and administer
  environments/rulesets. Review fork PRs as untrusted; keep fork Actions
  tokens read-only and do not send secrets or enable write tokens for fork
  workflows. Do not use privileged `pull_request_target` to execute fork code.
  The workflows' fork condition and role selection are PR-modifiable and are
  **not** an authorization boundary.
- [ ] Configure and verify the `DNS` and `KMS` environments with restricted
  deployment branches/tags and required independent reviewers, prevent
  self-review and administrator bypass where supported, and test both PR and
  `main` deployments. Ensure the branch rules actually admit intended PR merge
  refs and `main` while rejecting other refs. Environment approvals cover both
  plan and apply jobs; arrange a second reviewer or an explicitly approved
  alternative if solo operation makes this impossible. Do not rely on an
  environment branch rule alone to distinguish fork PRs.
- [ ] Verify the repository-wide OIDC subject template is `use_default: false`
  with `include_claim_keys` in order `repo`, `environment`, `event_name`,
  `ref`, and the AWS audience is `sts.amazonaws.com`. For **each** environment,
  compare actual token claims and AWS trust with `bootstrap/main.tf` and
  `bootstrap/kms.tf`: plan accepts only `pull_request` and
  `refs/pull/*/merge`; apply accepts only `push` and `refs/heads/main`, with
  their respective `DNS` or `KMS` environment and repository identity.
  The plan subject does not distinguish a fork from a same-repository PR.
  Environment protection and administrative review must restrict issuance
  before any PR can use that read-only role, including modified workflows.
- [ ] Set `TF_PLAN_ROLE_ARN` and `TF_APPLY_ROLE_ARN` for each environment from
  the corresponding bootstrap outputs; verify DNS and KMS resolve to their
  own roles rather than similarly named repository variables. Confirm plan
  roles are read-only and apply roles are scoped to their workload, state and
  lock; neither may access IAM or bootstrap state. Test allowed and denied
  role assumptions, including unapproved fork and modified workflow PRs and
  non-main pushes, without exposing token contents. Restrict changes to these settings
  and AWS policies to authorized administrators.
=======
- [Repository governance and maintainer configuration](docs/repository-governance.md)
- [Terraform state security and recovery](docs/state-security-and-recovery.md)
- [Bootstrap setup, monitoring, budget, and DNSSEC operations](bootstrap/README.md)
- [DNS configuration and deployment](dns/README.md)
- [KMS configuration and deployment](kms/README.md)
>>>>>>> origin/main
