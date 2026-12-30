# AWS KMS

Run bootstrap as an administrator first. Set the two variables from
`kms_github_actions_variables` in the GitHub environment named KMS.
The workflow plans same-repository pull requests and applies pushes to main.
State lives at `state/kms` in the shared bucket.

Replace `keys: {}` in config.yaml with a map like this to create a rotating
symmetric key in eu-west-2 with alias `alias/lab/backups`.

```yaml
keys:
  backups:
    description: Lab backup encryption
```

Keep map names stable. Terraform blocks key destruction. Bootstrap owns
the DNSSEC key. An administrator manages access for consumers.
