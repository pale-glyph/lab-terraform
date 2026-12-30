# Workload KMS keys

## Trust boundary

A human administrator creates rotating, single-region SYMMETRIC_DEFAULT
ENCRYPT_DECRYPT keys in eu-west-2 through bootstrap. Only the administrator
supplies the creation policy. Its account principal enables IAM delegation,
including the administrator's own kms:PutKeyPolicy permission for the normal
lockout safety check. Verify that permission before creation. No bypass is used.
Review existing broad IAM permissions first: account delegation also enables
existing IAM allows. Grant consumers only the required cryptographic actions
on specific key ARNs through administrator-reviewed IAM. Never use lab aliases
or the ManagedBy tag alone to authorize consumers.

A caller with CreateKey can submit its own resource policy, including grants
to third parties. Both CI roles explicitly deny CreateKey and deny key
operations even if a key policy grants them directly, except apply can create
aliases on approved workload keys. Both list aliases for refresh. Apply can
pair any approved alias with any approved key, so review the mapping.
Neither role can tag keys, change policies, grant access or use key material.
Bootstrap state holds key policies. CI state at state/kms holds aliases only.

## Administrator rollout

1. Pause KMS deployments and check both states and AWS inventory. The shipped
   maps are empty. If keys exist, stop CI, back up both states securely and
   match each existing workload key to a bootstrap/workload-keys.yaml entry.
   Import its ID into bootstrap at aws_kms_key.workload["backups"] using
   the appropriate name. Verify the ARN, policy, rotation and a no-replacement
   plan before removing aws_kms_key.keys["backups"] from KMS state with
   terraform state rm. Keep aws_kms_alias.keys addresses intact. Never import
   DNSSEC or unrelated keys. Stop on any unexpected destruction or replacement.
2. Apply bootstrap manually with the narrowed roles before enabling CI.
   Keep the KMS environment variables from kms_github_actions_variables.
   For a new key, obtain explicit cost approval and edit bootstrap/workload-keys.yaml:

   ```yaml
   keys:
     backups:
       description: Lab backup encryption
   ```

3. Refresh and review bootstrap immediately before applying. Check that the
   budget freeze policy is absent from the apply role. Its attachment blocks
   workload key changes via a Terraform precondition. The existing automatic
   CreateKey deny stays attached to CI during a freeze. A stale saved plan
   or direct administrator API call can bypass the Terraform check.
4. Copy the approved workload_key_arns output into kms/config.yaml:

   ```yaml
   keys:
     backups:
       arn: arn:aws:kms:eu-west-2:342321351656:key/REPLACE-WITH-KEY-ID
   ```

   Review the same-repository PR plan and merge to create alias/lab/backups.
   Keep names stable. Both resources use prevent_destroy. Bootstrap changes
   alone do not trigger the KMS workflow.

## Administrator verification (explicit approval required)

- In an approved sandbox, inspect the first bootstrap plan for one new key,
  rotation enabled, 30-day deletion window and account-only delegation.
  Apply once and verify DescribeKey, GetKeyPolicy, GetKeyRotationStatus and
  ListResourceTags. Confirm the alias target after CI apply. Repeat both plans
  with -detailed-exitcode and expect exit 0. Check CloudTrail for the creating
  administrator and the absence of CI policy writes.
- Simulate each CI role with the IAM policy simulator. Test CreateKey with
  and without tags and a custom policy. Expect denial. For an unrelated
  untagged key, a matching-tag unrelated key, the us-east-1 DNSSEC key and
  the workload key, test TagResource, PutKeyPolicy, CreateGrant, Decrypt,
  DisableKey and ScheduleKeyDeletion. Expect denial on every key. Never
  execute destructive calls. Inspect resource policies and grants separately.
- Simulate CreateAlias against both alias and target ARNs. Only apply should
  pass for an approved pair. Test an outside prefix and unrelated target.
  Verify plan can ListAliases and read KMS state with -lock=false but cannot
  write state or locks. Check both roles deny IAM and bootstrap state/lock.
- In a disposable checkout remove a configured key and expect prevent_destroy
  to reject the plan. Verify an active freeze blocks a new bootstrap key plan.
  Do not apply negative tests. Retain approved keys until separate cleanup approval.
