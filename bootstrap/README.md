# Bootstrap GitHub Actions access

This project configures the AWS identity provider and IAM roles used by the
[DNS](../.github/workflows/terraform-dns.yml) and
[KMS](../.github/workflows/terraform-kms.yml) workflows. A human administrator
runs it initially and whenever trust or permissions change. GitHub Actions does
not run bootstrap.

Every pull request runs credential-free formatting, TFLint, backend-disabled
initialization, validation, a mocked-provider regression test, and Checkov for
this root. These checks do not authenticate to AWS, read bootstrap state, or
plan/apply changes. Only an administrator performs the bootstrap plan and apply
described below.

Use the [administrator setup](#administrator-setup) for prerequisites and
initial provisioning, then consult the [monthly budget](#monthly-account-budget),
[DNS monitoring](#dns-monitoring), or [DNSSEC operations](#dnssec-operations)
runbook as needed. Review the [repository governance guide](../docs/repository-governance.md)
for GitHub-side controls that must be configured and verified separately.

## Access boundaries

Configure AWS GitHub OIDC with audience `sts.amazonaws.com` and set these
GitHub Actions environment variables to separate IAM role ARNs.

The workflow uses the DNS environment. Configure the repository OIDC subject
template with `use_default: false` and `include_claim_keys` in this order: `repo`,
`environment`, `event_name`, `ref`. This setting affects all workflows in the repository.
The subject prefix is `repo:pale-glyph@207222087/lab-terraform@1516845934:environment:DNS`.
KMS uses the same subject format with `environment:KMS`. The plan subject
does not distinguish fork PRs; see the
[repository governance guide](../docs/repository-governance.md) for environment
and repository controls.

| Variable | Trusted OIDC subject suffix | Route 53 access |
| --- | --- | --- |
| TF_PLAN_ROLE_ARN | `:event_name:pull_request:ref:refs/pull/*/merge` | Read only |
| TF_DRIFT_ROLE_ARN | `:event_name:schedule:ref:refs/heads/main` | Read only |
| TF_APPLY_ROLE_ARN | `:event_name:push:ref:refs/heads/main` | Read and manage DNS |

The DNS workflow uses a separate `drift` role for the weekly schedule; it
cannot assume either the PR plan or apply role. The KMS roles use the same
subjects with the `KMS` environment. Bootstrap outputs `TF_DRIFT_ROLE_ARN` in
both `github_actions_variables` and `kms_github_actions_variables`.

Each role family can list the bucket and read only its own root's state and
lock. Only the apply role can write its root's state and create or delete its
lock. The plan and drift roles are read-only for their workload and state.
Workflows run read-only plans with `-lock=false`; the schedule uses
`terraform plan -detailed-exitcode -input=false -lock=false`.
All roles explicitly deny access to IAM resources, `state/bootstrap` and
`state/bootstrap.tflock`. Keep bucket policy grants to CI scoped to the DNS
objects above. The apply role can change records only in the existing public
zone that [main.tf](main.tf) looks up by name.

## OIDC discovery hosting

Bootstrap also provisions the independent public HTTPS origin
`https://oidc.paleglyph.com`: a private, versioned S3 REST bucket, CloudFront
distribution with signed Origin Access Control (OAC) requests, and a
non-exportable ACM public certificate in `us-east-1`. The bucket starts empty.
No issuer or signing keys are generated here, and this endpoint is not a
functional issuer until a separate publication stage writes valid public
metadata.

### Ownership and permissions

Bootstrap owns the `oidc.paleglyph.com` A/AAAA aliases and the ACM
DNS-validation CNAME records in the existing `paleglyph.com` hosted zone. The
DNS root continues to manage only records listed in `dns/config.yaml`; do not
add these bootstrap-owned records there. ACM validation records are retained
for automatic certificate renewal. Bootstrap reads the existing zone directly
and does not consume DNS-root state, so this does not introduce a circular
state dependency. The protected hosted zone, its DNSSEC configuration, and the
DNS root's records remain intact.

Only these S3 object paths are allowed by the bucket policy for CloudFront
reads and by the publisher policy for object reads/writes:

| Public URL path | S3 object key |
| --- | --- |
| `/.well-known/openid-configuration` | `.well-known/openid-configuration` |
| `/openid/v1/jwks` | `openid/v1/jwks` |

The bucket blocks public access, enforces bucket ownership with ACLs disabled,
uses SSE-S3, enables versioning, denies insecure transport, and retains
noncurrent versions for ten years. It is protected with `prevent_destroy`.
CloudFront accepts HTTPS only, allows only GET/HEAD, uses TLS 1.2 or newer and
the `PriceClass_100` edge set, and forwards no cookies, headers, or query
strings. Its default and maximum cache lifetimes are configurable (defaults 60
and 300 seconds); 403/404 errors have a configurable five-second minimum cache
TTL. These short lifetimes allow prompt JWKS overlap and recovery, but clients
and resolvers can retain cached responses independently.

Bootstrap creates two **unattached** IAM policies and outputs their ARNs:
`oidc_publisher_policy_arn` grants current/version reads, version listing with
the two object prefixes, and writes to the two exact objects; it grants no
delete or bucket administration. `oidc_invalidation_policy_arn` separately
grants only `cloudfront:CreateInvalidation` on this distribution. An
administrator should assign these to a dedicated human-operated IAM Identity
Center permission set or role only when publication is ready. Do not grant
these permissions to Flux, CI, K3s workloads, or any principal whose trust
depends on the published keys. Do not create publisher access keys.

The IAM policy's prefix-constrained version listing returns version metadata
for matching prefixes, but object read/write permissions remain limited to
the two exact keys. Publish small JSON objects with `s3api put-object` and an
appropriate `Content-Type` and `Cache-Control`; no multipart-upload permission
is included. Keep documents public-only: never publish signing private keys,
Kubernetes API content, or other objects.

### Deployment and publication

1. A human administrator reviews the bootstrap configuration and its proposed
   changes, then runs the existing manual bootstrap deployment procedure below.
   CI's formatting, lint, validation, regression-test, and Checkov checks are
   static only; CI never authenticates to AWS, reads bootstrap state, or runs a
   bootstrap plan/apply.
2. The apply creates the bucket, ACM DNS validation records, waits for ACM
   issuance, then creates the distribution and Route 53 aliases. It does not
   publish any document. Check the `oidc_issuer_url`, `oidc_bucket_name`,
   `oidc_cloudfront_distribution_id`, `oidc_required_object_paths`, and
   publisher policy outputs. A distribution can take time to deploy.
3. Before any publisher role is assigned, a separately approved publication
   stage must define and validate the discovery document and JWKS, including
   issuer URL, key IDs, algorithm/use, and overlap of old/new public keys.
   Assign the publisher policy to a dedicated human role using short-lived
   Identity Center credentials. Assign the invalidation policy only if
   operationally required.
4. Publish only the two exact object keys. For example, with the dedicated
   publisher role selected in the CLI profile and the documents prepared and
   reviewed locally:

   ```sh
   BUCKET="$(terraform -chdir=bootstrap output -raw oidc_bucket_name)"
   aws s3api put-object --bucket "$BUCKET" \
     --key .well-known/openid-configuration --body ./openid-configuration.json \
     --content-type application/json --cache-control 'public, max-age=60'
   aws s3api put-object --bucket "$BUCKET" \
     --key openid/v1/jwks --body ./jwks.json \
     --content-type application/json --cache-control 'public, max-age=60'
   ```

   No placeholder or synthetic JWKS belongs at this production issuer. The
   URL becomes a functional issuer only after the separate publication stage
   has completed and the documents have been verified.

### Rollback, recovery, and verification

Retain object versions as the first recovery option. The publisher can list
versions and read a selected old version for either permitted key; restore by
writing the reviewed contents back to the same key, which creates a new current
version. Do not delete versions. A trusted administrator can use S3 version
recovery if publisher access is unavailable. Confirm the chosen version and
issuer/key overlap before restoring, then allow caches and clients to refresh;
use the optional narrowly scoped invalidation only when necessary. To roll
back hosting changes, review a bootstrap plan and remove/restore only the
affected CloudFront or Route 53 configuration. Preserve the bucket and its
versions; its destruction guard must not be bypassed as routine rollback.

After deployment and after publication, check:

```sh
dig +short oidc.paleglyph.com A
dig +short oidc.paleglyph.com AAAA
openssl s_client -connect oidc.paleglyph.com:443 \
  -servername oidc.paleglyph.com </dev/null
curl -sS -D - -o /dev/null https://oidc.paleglyph.com/.well-known/openid-configuration
curl -sS -D - -o /dev/null https://oidc.paleglyph.com/openid/v1/jwks
curl -sS -D - -o /dev/null https://oidc.paleglyph.com/unexpected
```

Confirm DNS aliases resolve to CloudFront, the certificate is valid for the
hostname with TLS 1.2+, and the two intended paths return the published
documents after publication. The unexpected path must be denied (normally
403); it must not return an object. Before publication, both intended paths
are expected to return an error because the bucket is empty. Verify direct
anonymous S3 access is denied even after publication:

```sh
BUCKET="$(terraform -chdir=bootstrap output -raw oidc_bucket_name)"
aws s3api get-object --no-sign-request --bucket "$BUCKET" \
  --key .well-known/openid-configuration /tmp/oidc-public-access-check
```

That direct S3 request must fail with AccessDenied. Separately verify authorized
CloudFront delivery with `curl` after publication. Validate the discovery
document's issuer and JWKS URI, and ensure the JWKS contains only the intended
public keys and required overlap; never use mock keys at the production URL.
Exercise synthetic documents only in an isolated non-production account or
hostname.

### Cost and monitoring

ACM public certificates and Route 53 aliases add no certificate charge or new
hosted-zone charge. The `PriceClass_100` CloudFront distribution has no
dedicated IP, WAF, or access logging enabled; the empty bucket has negligible
storage and request use. At sparse metadata traffic, expected marginal usage
cost is low (typically cents to low single-digit USD monthly), but actual
CloudFront data transfer/HTTPS request and S3 request/storage charges depend on
traffic, region, and current pricing. The ten-year noncurrent-version
retention protects key recovery but can accumulate storage if documents are
changed frequently. Do not enable standard access logs without reviewing
their ongoing S3 cost.

The existing $15 monthly account budget and its alerts are account-wide
operational signals, not a hard cap; the $12 action only blocks new KMS keys.
CloudFront traffic or other account usage can exceed the budget. Review
CloudFront request, data-transfer, and 4xx/5xx metrics and AWS billing/budget
notifications. Keep traffic modest, and investigate unexpected request volume,
cache errors, or storage growth. Do not claim a guaranteed maximum cost.

## Scheduled drift checks

The DNS and KMS workflows check for drift every Monday at 07:17 UTC on
`main`. A schedule is a separate, non-required operational check; it does not
change PR-required statuses. Exit code 0 reports no changes, exit code 2
reports drift, and every other exit is a check failure. Drift and failure runs
fail with a generic GitHub Actions annotation and summary; Terraform output,
including plan details, is suppressed and no plan artifact is uploaded.
Configure maintainers to receive workflow-failure notifications in GitHub
Actions and review the failed run's summary. For drift, manually run a
read-only plan and review it before deciding whether to make a configuration
change or apply anything.

The check shares the Terraform job's concurrency group with `main` deployments,
does not cancel an in-progress run, and has no apply step. It queues behind
another run in that group; GitHub may replace a pending run with a newer run in
the same group. `-lock=false` avoids granting or acquiring the state lock but
cannot coordinate with out-of-band Terraform operators or other state writers;
a plan overlapping such changes may be transient or inconsistent. If the check
fails during an apply or reports a transient AWS/state read error, wait for the
state to settle and rerun the workflow manually. Repeated failures require
operator investigation.

Before enabling reliance on the schedule, an administrator must apply the
reviewed bootstrap changes, set each GitHub environment's
`TF_DRIFT_ROLE_ARN` from its bootstrap output, and verify that the `DNS` and
`KMS` environments permit only the intended `main` schedule deployment and
that OIDC trust matches the exact schedule subjects above. Do not broaden plan
or apply trust to authorize schedules. Bootstrap remains human-operated and
must never run in CI.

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
$7.50 and $15 actual spend and when the forecast exceeds $15. The alert topic
has no email subscription until an administrator creates and confirms one.

At $12 actual spend AWS Budgets sends an action notification and blocks
new keys through the KMS apply role for the rest of the month. Billing
data arrives late. Existing resources, DNS queries, logs and provisioning
by other principals can still incur charges above $15. Alerts and the budget
freeze are operational signals and safeguards, not guarantees of DNS
availability or a hard billing cap.

## DNS monitoring

Bootstrap sends public Route 53 queries to /aws/route53/paleglyph.com in
us-east-1 with seven-day retention. After applying, subscribe the alert
recipient to the SNS topic from `dnssec_alert_topic_arn` in us-east-1.
Confirm the email subscription to receive DNSSEC internal failure and signing
key action alerts. Like the budget topic, this topic has no email subscription
until an administrator creates and confirms one.

Set `ZONE_ID` to the public hosted-zone ID first (the DNSSEC section below
shows the related Route 53 status check). To check query-log delivery, make a
DNS query and then inspect recent events:

```sh
dig paleglyph.com A
aws logs tail /aws/route53/paleglyph.com --since 10m --region us-east-1
```

Allow time for delivery. If no events appear, check that the hosted zone has a
query-logging configuration pointing to this log group, that its resource
policy permits Route 53 delivery, and that the query was for this public zone:

```sh
aws route53 list-query-logging-configs \
  --hosted-zone-id "$ZONE_ID" --region us-east-1
```

The log group retains events for seven days.

To test email delivery without waiting for a real alarm or budget threshold,
publish a test message to each topic. These commands send real email to every
confirmed subscriber; they do not simulate the budget calculation or action:

```sh
aws sns publish \
  --topic-arn "$(terraform -chdir=bootstrap output -raw dnssec_alert_topic_arn)" \
  --message "DNSSEC SNS subscription delivery test" \
  --region us-east-1
aws sns publish \
  --topic-arn "$(terraform -chdir=bootstrap output -raw budget_alert_topic_arn)" \
  --message "Budget SNS subscription delivery test" \
  --region us-east-1
```

Check that each topic lists the expected email endpoint with a subscription ARN
other than `PendingConfirmation`:

```sh
aws sns list-subscriptions-by-topic \
  --topic-arn "$(terraform -chdir=bootstrap output -raw dnssec_alert_topic_arn)" \
  --region us-east-1
aws sns list-subscriptions-by-topic \
  --topic-arn "$(terraform -chdir=bootstrap output -raw budget_alert_topic_arn)" \
  --region us-east-1
```

To test the DNSSEC alarm path as well as its subscription, an administrator can
temporarily set each alarm to `ALARM`; this sends its configured SNS action and
the next metric evaluation can return it to its evaluated state. Run this only
when an intentional test notification is acceptable:

```sh
aws cloudwatch set-alarm-state \
  --alarm-name paleglyph.com-DNSSECInternalFailure \
  --state-value ALARM --state-reason "Administrator notification test" \
  --region us-east-1
aws cloudwatch set-alarm-state \
  --alarm-name paleglyph.com-DNSSECKeySigningKeysNeedingAction \
  --state-value ALARM --state-reason "Administrator notification test" \
  --region us-east-1
```

Do not create spend or force the budget action to test its notification. The
SNS publish verifies delivery to subscribers; it does not verify AWS Budgets'
threshold detection or IAM-policy action.

## DNSSEC operations

DNSSEC and its registrar DS record are managed by a human administrator, not
the DNS record workflow. The hosted-zone DNSSEC configuration and key-signing
key (KSK) have Terraform `prevent_destroy` protection, in addition to the
signing KMS key. A normal plan that would destroy or replace any of them must
be stopped and reviewed; do not remove these protections as routine
maintenance. These procedures do not change AWS or registrar resources by
themselves.

### Enable signing and publish DS

1. Confirm the account, public `paleglyph.com` hosted zone, registrar access,
   administrator AWS profile, and recovery contact. From the repository root,
   initialize and review bootstrap. Do not approve unrelated changes:

   ```sh
   export AWS_PROFILE=admin
   terraform -chdir=bootstrap init
   terraform -chdir=bootstrap plan
   ```

2. Apply only the reviewed bootstrap plan. Then check Route 53's signing and
   KSK status. Replace `ZONE_ID` with the ID of the public hosted zone:

   ```sh
   export ZONE_ID=ZXXXXXXXXXXXXX
   aws route53 get-dnssec --hosted-zone-id "$ZONE_ID" --region us-east-1
   ```

   Confirm the zone is signing and the intended KSK is `ACTIVE`. Do not
   publish DS until the authoritative servers return the signed DNSKEY set.
   The DS value managed by Terraform is available with:

   ```sh
   terraform -chdir=bootstrap output -raw dnssec_ds_record
   ```

3. At the domain registrar, publish that exact DS record for `paleglyph.com`.
   Preserve every field in the output (key tag, signing algorithm, digest type,
   and digest). Do not remove or replace an existing DS during initial
   enablement. Registrar publication and parent-zone propagation are separate
   from the Terraform apply.

4. Verify the child and parent data and end-to-end validation:

   ```sh
   dig +short NS paleglyph.com
   dig @<authoritative-name-server> paleglyph.com DNSKEY +dnssec +norecurse
   dig @<authoritative-name-server> paleglyph.com A +dnssec +norecurse
   dig paleglyph.com DS @a.gtld-servers.net +dnssec +norecurse
   dig +trace paleglyph.com DS
   delv paleglyph.com A
   ```

   The authoritative DNSKEY response should include its RRSIG; the parent DS
   must match the published DS. `delv` should validate the chain. Alternatively,
   use `dig +dnssec paleglyph.com A` against a trusted validating resolver and
   confirm the `ad` flag. Check from more than one network/resolver if
   practical.

5. Allow for the registrar's publication delay and DNS caches. Check the DS
   TTL at the parent and wait for registrar propagation and at least the
   previous DS TTL before considering old parent data expired. Do not assume a
   successful registrar form submission means every resolver has the new DS.

### Planned KSK rollover

Never replace the existing KSK in place. Stage a second KSK under a unique name
and keep both KSKs and their signing keys available while changing the
registrar. Verify the new KSK is `ACTIVE`, its DNSKEY is served and its DS is
available before publishing the additional DS. Keep the old DS at the parent
until the new DS is visible and the new chain validates. Then remove only the
old DS at the registrar, wait at least the old DS TTL and parent propagation,
and verify the parent no longer serves it before deactivating or retiring the
old KSK and its KMS key.

Keep both DS records and both signing keys usable throughout the overlap; do
not remove an old key while resolvers may still have the old DS cached.
Terraform's destruction guard will block retirement until a separately
reviewed configuration change explicitly permits it. Preserve the hosted zone
and its records throughout rollover.

### Emergency recovery after signing-key loss

If the signing KMS key is unavailable, DNSSEC validation may fail while its DS
remains at the registrar. First determine whether access to the existing key
can be restored without changing it. If the key is irrecoverable, do not
destroy the hosted zone or its DNS records. Use registrar access to remove all
DS records for the zone, then wait for registrar propagation and at least the
parent DS TTL. Query the `.com` authoritative servers and verify that no DS
remains before disabling Route 53 signing:

```sh
dig paleglyph.com DS @a.gtld-servers.net +dnssec +norecurse
aws route53 disable-hosted-zone-dnssec \
  --hosted-zone-id "$ZONE_ID" --region us-east-1
aws route53 get-dnssec --hosted-zone-id "$ZONE_ID" --region us-east-1
```

Confirm the parent no longer returns DS and that ordinary DNS answers work
through validating resolvers before treating the zone as recovered; it is now
unsigned and has no DNSSEC validation. To restore DNSSEC, provision a new
signing KMS key and KSK, enable signing, verify authoritative DNSKEY/RRSIG and
the new DS, and only then publish that DS at the registrar as described above.
Do not run bootstrap apply until the emergency changes have been reconciled
with Terraform configuration and state: it may otherwise attempt to restore
the prior signing configuration. Preserve the destruction guards except for a
separately reviewed, unavoidable retirement.

### Intentional DNSSEC disablement

Disable DNSSEC only as a planned, coordinated change. First remove every DS
record for the zone at the registrar. Wait for registrar propagation and at
least the parent DS TTL, and verify no parent server returns DS. Only then
disable hosted-zone signing and verify the Route 53 status. Retire KSK/KMS
resources only after signing is disabled and the parent DS is gone; their
destruction protections require a separate reviewed change. Do not delete the
hosted zone or DNS records as part of DNSSEC disablement.
