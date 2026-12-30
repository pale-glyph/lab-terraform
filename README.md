# Dev Lab Infrastructure on AWS

This repository uses Terraform to manage development-lab infrastructure. Its
first workload is public DNS for `paleglyph.com`; it also provisions workload
AWS KMS keys.

## Architecture and ownership

| Root | Manages | Owner and deployment |
| --- | --- | --- |
| [DNS](dns/README.md) | Records in the existing protected Route 53 zone | GitHub Actions deploys records; an administrator manages zone settings and DNSSEC. |
| [KMS](kms/README.md) | Symmetric keys and aliases in `eu-west-2` | GitHub Actions manages configured keys; an administrator manages consumer access. |
| [Workload identity](workload-identity/README.md) | Exact K3s service-account IAM roles and typed key-decrypt grants | Human administrator only; the Actions workflow runs credential-free checks and never plans or applies IAM. |
| [Bootstrap](bootstrap/README.md) | GitHub OIDC provider, CI roles and policies, DNSSEC, monitoring, budget alerts, and OIDC discovery hosting | Human administrator only; never run by CI. |

DNS and KMS use separate state and lock objects in the existing,
human-managed S3 bucket. Bootstrap has its own state in that bucket. CI roles
are restricted to their workload and cannot administer IAM or bootstrap state.
See [state security and recovery](docs/state-security-and-recovery.md) for the
bucket ownership, access boundaries, and recovery procedures.

Bootstrap owns the `oidc.paleglyph.com` Route 53 aliases and ACM DNS-validation
records as well as its hosting resources. The DNS root continues to own only
the records in [`dns/config.yaml`](dns/config.yaml); do not add records already
managed by bootstrap there. The endpoint remains empty and is not a functional
issuer until a separate, human-authorized publication stage writes the two
public metadata objects. See the [OIDC hosting runbook](bootstrap/README.md#oidc-discovery-hosting)
for deployment order, publisher permissions, recovery, and cost monitoring.

## Getting started

Choose a Terraform root and follow its guide to edit configuration, validate
changes, and review or deploy them:

| Guide | Configuration |
| --- | --- |
| [DNS](dns/README.md) | [`dns/config.yaml`](dns/config.yaml) |
| [KMS](kms/README.md) | [`kms/config.yaml`](kms/config.yaml) |
| [Workload identity](workload-identity/README.md) | [`workload-identity/config.yaml`](workload-identity/config.yaml) |
| [Bootstrap](bootstrap/README.md) | Human-operated AWS identity and access setup |

Before relying on repository controls, review the
[repository governance guide](docs/repository-governance.md). It documents
maintainer-configured protections and required-check limitations; these are
not all implemented by repository code.

## Validation

For each changed root (`bootstrap`, `dns`, `kms`, or `workload-identity`), run from the repository
root using Terraform 1.10 or later within 1.x:

```sh
terraform -chdir=dns fmt -check -recursive
terraform -chdir=dns init -backend=false -lockfile=readonly
terraform -chdir=dns validate
```

Replace `dns` with the changed root. These checks do not access remote state or
apply changes. Bootstrap CI checks use a disabled backend and committed
provider lock; only an administrator runs bootstrap plans and applies. Do not
commit credentials, state, saved plans or `.terraform` directories; commit
provider lock files only when intentionally changing provider versions.

The workload-identity root additionally runs `terraform test` with a mocked
AWS provider and no credentials. Its dedicated workflow is deliberately credential-free;
weekly runs validate configuration and generated policies but do not check AWS
drift. Do not configure CI IAM credentials or apply until the human-admin
authorization review in the [workload-identity guide](workload-identity/README.md)
is complete.

The [Quality workflow](.github/workflows/quality.yml) runs on every PR, including
forks, and on pushes to `main`. Without AWS credentials or an OIDC token, it
checks formatting recursively, runs TFLint's bundled Terraform rules, and
initializes and validates bootstrap, DNS, KMS, and workload-identity with
their committed provider locks and backends disabled. It also runs mocked
configuration-regression tests for bootstrap and workload identity. This is
credential-free static validation only; bootstrap plans and applies remain
human-operated. The Security workflow scans bootstrap with the same pinned
Checkov image used for the other Terraform roots; that job contributes to the
existing `security-required` PR check. TFLint complements Checkov with
Terraform-language and maintenance checks rather than adding another
cloud-security ruleset.

Gitleaks scans the checked-out tree and the full history reachable from the
checked-out commit, not just the PR diff. Findings are redacted in logs and no
report artifact is uploaded. Treat any real finding, including a historical
one, as compromised: revoke or rotate the credential and remove it from the
current tree. Coordinate any history cleanup separately; rewriting history alone
does not revoke a credential. For a confirmed false positive or a remediated
historical finding that still blocks the scan, review a narrowly scoped
fingerprint in `.gitleaksignore` with a rationale; do not commit secret values
or an unredacted baseline. Inline `gitleaks:allow` comments are ignored by CI.

Configure these five stable Actions job checks as required in branch
protection/rulesets: `quality-required`, `security-required`,
`terraform-dns-required`, `terraform-kms-required`, and
`terraform-workload-identity-required`. See the repository governance guide for
the test matrix, fork-PR reproduction process, and limitations: PR-controlled
workflow definitions are not an independently enforced trust boundary, so
workflow review and CODEOWNERS guidance remain necessary.

## Documentation

- [Repository governance and maintainer configuration](docs/repository-governance.md)
- [Terraform state security and recovery](docs/state-security-and-recovery.md)
- [Bootstrap setup, monitoring, budget, and DNSSEC operations](bootstrap/README.md)
- [DNS configuration and deployment](dns/README.md)
- [KMS configuration and deployment](kms/README.md)
- [Kubernetes workload identity](workload-identity/README.md)
