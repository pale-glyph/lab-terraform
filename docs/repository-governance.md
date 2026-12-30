# Repository governance and maintainer configuration

This guide covers human-managed GitHub controls and their verification. These
are **configuration and verification tasks**, not guarantees supplied by this
repository. Do not change live GitHub settings or AWS trust without approval.
GitHub feature availability and bypass semantics depend on the plan and
ruleset; verify them before relying on them.

## Ownership and `main`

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

## Required checks

- [ ] Require these exact workflow job checks in branch protection/rulesets:
  `quality-required`, `security-required`, `terraform-dns-required`,
  `terraform-kms-required`, and `terraform-workload-identity-required`.
  Select the check from the matching workflow (`Quality`, `Security`,
  `Terraform DNS`, `Terraform KMS`, or `Terraform workload identity`) and bind
  it to GitHub Actions as the source where GitHub offers that choice. Each
  summary job is always evaluated for PRs to `main` and requires its
  dependencies to succeed, except that Terraform summaries accept skipped
  root jobs only after successful path detection reports the root inapplicable.
- [ ] The DNS, KMS and workload-identity workflows now run for every PR to
  `main`; their applicability jobs compare the base and head commits, including
  rename/delete paths. Any `.github/workflows/**` or `.github/scripts/**`
  change makes all three Terraform roots applicable. The DNS and KMS summaries
  fail for applicable fork changes because their AWS-backed plans cannot safely
  run there. Workload-identity checks remain credential-free and run on forks.
  Push/apply and scheduled drift filters remain scoped as before.
- [ ] For an applicable DNS or KMS fork change, a maintainer must review the
  PR and workflow changes first, then reproduce the reviewed commit on a
  same-repository branch to obtain the read-only plan and required success
  checks. Do not rerun or otherwise grant AWS/OIDC access to untrusted fork
  code. A check failure, cancellation, missing dependency or unexpected skip
  blocks the summary; fix or investigate it rather than treating it as passed.
- [ ] Validate the required-check behavior with this matrix before relying on
  the checks:

  | PR change/scenario | Expected result |
  | --- | --- |
  | Unrelated files or documentation only | All five named checks report success; DNS/KMS/workload-identity root jobs are skipped only after successful inapplicability detection. |
  | Bootstrap root change | `quality-required` requires credential-free validation and regression tests; `security-required` requires bootstrap Checkov; neither runs a plan/apply or accesses AWS/state. |
  | DNS or KMS root change | Matching Checkov and trusted PR plan succeed; corresponding summary succeeds. |
  | Workload-identity root change | Checkov and credential-free Terraform validation/tests succeed; summary succeeds. |
  | Workflow or applicability script change | All three Terraform roots are applicable and their checks must succeed. |
  | DNS/KMS change from a fork | Checkov may run without credentials; summary fails because the plan is skipped. |
  | Failed, cancelled, missing or unexpectedly skipped dependency; detector failure | Corresponding summary fails. |
  | README-only root change | Root validation jobs are skipped after successful path detection; the summary succeeds. |
- [ ] These jobs make required status checks practical to select, but a
  PR-controlled workflow definition is not an independently enforced trust
  boundary. A PR can modify the workflow or applicability logic that reports
  its own result. Retain workflow review and CODEOWNERS protections, and
  manually review bootstrap changes; do not treat these checks as a trusted
  external gate or as a substitute for review.

## Environments, forks and AWS trust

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
  `refs/pull/*/merge`; drift accepts only `schedule` and
  `refs/heads/main`; apply accepts only `push` and `refs/heads/main`, with
  their respective `DNS` or `KMS` environment and repository identity.
  The plan subject does not distinguish a fork from a same-repository PR.
  Environment protection and administrative review must restrict issuance
  before any PR can use that read-only role, including modified workflows.
- [ ] Set `TF_PLAN_ROLE_ARN` and `TF_APPLY_ROLE_ARN` for each environment from
  the corresponding bootstrap outputs; set `TF_DRIFT_ROLE_ARN` as well before
  relying on the weekly schedules. Verify DNS and KMS resolve to their own
  roles rather than similarly named repository variables. Confirm plan and
  drift roles are read-only and apply roles are scoped to their workload,
  state and lock; none may access IAM or bootstrap state. Test allowed and
  denied role assumptions, including schedule refs other than `main`,
  unapproved fork and modified workflow PRs and non-main pushes, without
  exposing token contents. Restrict changes to these settings and AWS
  policies to authorized administrators.
- [ ] Keep the weekly scheduled drift workflows as operational visibility,
  separate from PR-required checks. Configure maintainers to receive
  GitHub Actions workflow-failure notifications. They suppress plan output
  and report only a generic drift or failure status; review the summary and
  manually run a read-only plan to investigate. The schedule shares
  per-workload Terraform concurrency with deployments and uses unlocked
  plans, so transient/inconsistent reads can occur with out-of-band state
  changes; wait for writers to finish and rerun before acting on a failed
  check. Follow the [bootstrap guide](../bootstrap/README.md) for manual
  rollout and role setup.

## Workload-identity provisioning

- [ ] Keep workload-identity IAM provisioning human-operated until an
  independently enforced mechanism has been validated to constrain both
  `AssumeRolePolicyDocument` and role policy writes to reviewed exact content.
  An IAM permissions boundary, role path, tags, Terraform schema, or
  PR-modifiable workflow condition is not sufficient. No workload-identity
  apply or drift role is currently created; do not add a broad IAM role as a
  workaround.
- [ ] Before any future CI plan role, validate its `workload-identity`
  environment, immutable trust, least-privilege read access, untrusted-fork
  isolation, review gate, and issuer claims. A plan must not be able to mutate
  IAM or access another root's state.
- [ ] Before first workload apply, independently validate the provider,
  administrator-owned boundary, exact trust/policy enforcement, state access,
  and allowed/denied behavior in an isolated AWS account as described in the
  [workload-identity guide](../workload-identity/README.md). Simulation alone
  is not proof of effective authorization.

## Related operational guides

- [Bootstrap setup and operational runbooks](../bootstrap/README.md)
- [Terraform state security and recovery](state-security-and-recovery.md)
- [DNS workload](../dns/README.md)
- [KMS workload](../kms/README.md)
