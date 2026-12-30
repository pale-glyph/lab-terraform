# Public DNS for paleglyph.com

This project manages the existing public Route 53 hosted zone and its records.
[main.tf](main.tf) sets `prevent_destroy = true` on the zone. An administrator
handles zone settings. The [bootstrap project](../bootstrap/README.md) grants
GitHub Actions permission to deploy record changes within this zone.

## Change a record

Edit [config.yaml](config.yaml). Terraform creates one Route 53 record set per
entry under `records`. For example, this entry points `lab.paleglyph.com` at
the lab server with a five-minute TTL.

```yaml
records:
  lab:
    name: lab
    type: CNAME
    ttl: 300
    values:
      - vps-ea657f5b.vps.ovh.net
```

The map key (`lab`) identifies the record in Terraform state. Keep it stable
when updating values. Use `@` for the zone apex or a relative name such as
`lab` or `"*.lab"`. Terraform appends the configured zone to relative names.
Specify the TTL in seconds and supply record data as a list under `values`.

## Review and deploy

The [workflow](../.github/workflows/terraform-dns.yml) runs for changes to the workflow file itself
or to files under `dns/**` except `README.md` files. README-only changes skip the workflow.

1. Open a same-repository pull request targeting `main`. Review the plan in
   the Actions log. The read-only plan role runs with `-lock=false`.
2. Merge the pull request. Every matching push to `main`, including a direct
   push, generates a fresh plan and applies that saved plan. Require pull
   requests on `main` to restrict deployments to merges.

The apply role writes state to `state/lab` in the existing S3 bucket and
creates and deletes `state/lab.tflock`. Deployment jobs run one at a time
and wait up to five minutes to acquire the lock.

The workflow also runs a weekly read-only drift check against `main`. Drift
or check errors fail that scheduled run with a generic summary; plan contents
are not published. See the [bootstrap guide](../bootstrap/README.md) for
notifications, limitations, retries, and the administrator-led rollout.

## Local checks

Use Terraform 1.10 or later within the 1.x series. Run from the repository root.

```sh
terraform -chdir=dns fmt -check
terraform -chdir=dns init -backend=false -lockfile=readonly
terraform -chdir=dns validate
```

Review the pull request plan to check how Terraform interprets the YAML.

## Troubleshooting

- For YAML or Terraform validation errors, check the `records` mapping and run
  the local checks above. Record names are relative to the configured zone;
  use `@` for the apex.
- Review the plan before merge to confirm the intended name, type, TTL, and
  values. If an apply cannot find the zone or update a record, ask an
  administrator to verify the existing public zone and the DNS apply role's
  access; do not broaden CI permissions as a workaround.
- For query logging, DNSSEC, registrar DS records, or alert delivery, follow
  the [bootstrap operational runbooks](../bootstrap/README.md). For state
  access or recovery, use the [state security guide](../docs/state-security-and-recovery.md).
