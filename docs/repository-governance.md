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

- [ ] **Independent enforcement is not configured by this repository.** The
  reference policy in `scripts/pr_gate_policy.py` and its tests specify
  fail-closed behavior; they do not authenticate GitHub evidence, protect their
  own definition, or create a required status. Do not require the same-repo
  `Quality`, `Security`, or Terraform workflow checks as proof of enforcement:
  PRs can modify those workflow definitions.
- [ ] Before enabling merges, configure a `main` branch ruleset (or equivalent
  branch protection) to require PRs and a stable `Trusted PR gate / evaluate`
  check from its expected GitHub App. The trusted gate must be administered
  outside this PR's control—for example, an organization ruleset requiring a
  workflow from a separately protected repository, if that feature is
  available on the organization's GitHub plan, or a separately administered
  GitHub App. Restrict changes to that workflow/App, ruleset and check
  publisher to authorized administrators. A local workflow, reusable workflow
  called from a PR-modifiable file, or same-repository check without a bound
  trusted source is not independent enforcement. Verify required-workflow
  support and bypass semantics for the actual plan; if unavailable, use the
  external App or keep merges blocked.
- [ ] Configure the trusted gate to inspect the current PR revision and both
  old and new names for renames. It must use only its trusted definition to
  run credential-free Quality (format/lint/validate, including bootstrap, and
  secret scanning) and Security (`zizmor`) for every PR. Require, by workflow
  identity as well as job name, DNS `checkov` and `terraform` (successful
  read-only plan) for non-README DNS changes or
  `.github/workflows/terraform-dns.yml`; similarly require KMS checks for
  applicable KMS changes. Bootstrap remains human-plan/apply only; its
  configuration still receives Quality validation and human review.
- [ ] Accept only evidence for the current PR revision from the expected
  trusted publisher, based on definitions whose integrity the gate has
  verified. Missing, pending, cancelled, failed, skipped, duplicate/ambiguous,
  wrong-source, wrong-revision, or untrusted-definition evidence fails closed.
  An inapplicable DNS/KMS pair may pass only when the trusted gate establishes
  inapplicability from the complete changed-file list. The executable policy
  reference rejects missing or non-success statuses and distinguishes checks
  by workflow path, job, source, and head SHA; it also requires independent
  code-owner review for changed workflow definitions.
- [ ] Keep fork PR checks credential-free with read-only tokens; never use
  `pull_request_target` to execute PR code or expose credentials. A DNS/KMS
  fork PR cannot pass on the expected skipped Terraform job: require trusted
  review, then a same-repository execution of the reviewed revision where the
  protected DNS/KMS environment and AWS OIDC trust permit the read-only plan.
  Verify that the plan corresponds to the reviewed diff and do not run
  untrusted code with elevated credentials. Checkov and all static checks can
  run in the credential-free gate.
- [ ] Exact operator verification before relying on enforcement:
  1. Confirm the ruleset targets `main`, requires PRs, disallows deletion and
     force pushes, and requires the source-bound `Trusted PR gate / evaluate`
     status. Ensure administrators and maintainers cannot bypass required
     checks or alter the gate without an audited, authorized change.
  2. Require CODEOWNERS review for workflow, bootstrap, and policy changes;
     require at least one independent approval, dismiss stale approvals, and
     resolve conversations. Confirm authors cannot approve their own PR.
  3. Test unrelated, DNS, KMS, README-only, bootstrap, workflow-only, renamed,
     and fork PRs. Inject/observe missing, pending, failed, cancelled, skipped,
     wrong-source, and wrong-revision checks; only accurately determined
     inapplicable root checks may pass without running.
  4. Verify DNS/KMS environment reviewers, allowed refs, OIDC claims, and
     role scopes independently against `bootstrap/README.md`. Confirm plan
     roles remain read-only and no PR workflow can use apply or IAM access.
  5. Confirm protection and gate behavior after a ruleset/workflow update and
     after a check publisher outage. A missing or unavailable gate must block.
- [ ] **Single-maintainer and plan limitation:** CODEOWNERS does not supply an
  independent reviewer, and a solo maintainer cannot satisfy an independent
  approval requirement. Do not silently relax review or use an unscoped
  bypass. Obtain a second reviewer, or document and audit a narrowly scoped
  PR-only exception only if GitHub supports it without allowing direct pushes,
  disabling checks, or bypassing environments. If neither independent
  enforcement nor an independent reviewer is available, the explicit
  alternative is to leave merges blocked; any exceptional maintainer approval
  must be manual, documented, and must not be represented as a passing gate.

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

## Related operational guides

- [Bootstrap setup and operational runbooks](../bootstrap/README.md)
- [Terraform state security and recovery](state-security-and-recovery.md)
- [DNS workload](../dns/README.md)
- [KMS workload](../kms/README.md)
