# Repository guidance

## Terraform roots

- DNS records are configured in `dns/config.yaml`; KMS keys are configured in
  `kms/config.yaml`. Preserve the hosted-zone and key destruction protections.
- Bootstrap owns GitHub OIDC trust, IAM roles and CI permissions. A human
  administrator runs it; never run bootstrap in GitHub Actions.
- Use the existing human-managed S3 bucket and keep bootstrap state at
  `state/bootstrap`, DNS at `state/lab`, and KMS at `state/kms`, each with its
  own `.tflock` object.

## CI and trust boundaries

- Keep DNS and KMS plan roles read-only for their workload, state, and lock;
  run PR plans with `-lock=false`. Restrict apply permissions to the workload,
  state, and lock; only apply may delete its lock.
- Limit DNS apply writes to records in the existing hosted zone. Keep all CI
  roles denied access to IAM resources and bootstrap state and lock objects.
- Treat PR workflows and fork conditions as untrusted, not as authorization
  boundaries. Do not change live GitHub settings or AWS trust without approval.

## Authoritative guidance

- Use the [root README](README.md) to navigate project documentation.
- Follow [repository governance](docs/repository-governance.md) for human-
  configured branch protections, required checks, environments, fork controls,
  and OIDC verification.
- Follow each root's guide for configuration and validation:
  [bootstrap](bootstrap/README.md), [DNS](dns/README.md), and [KMS](kms/README.md).
- Follow [state security and recovery](docs/state-security-and-recovery.md)
  for shared-bucket security and recovery procedures.
