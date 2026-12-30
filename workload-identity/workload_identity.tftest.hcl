mock_provider "aws" {
  mock_data "aws_kms_alias" {
    defaults = {
      target_key_arn = "arn:aws:kms:eu-west-2:342321351656:key/00000000-0000-0000-0000-000000000001"
    }
  }
}

run "exact_trust_and_scoped_policy" {
  command = apply

  variables {
    config_file = "tests/fixtures/valid.yaml"
  }

  assert {
    condition     = aws_iam_role.workloads["flux-sops"].path == "/lab/workloads/"
    error_message = "Workload roles must use the dedicated stable path."
  }

  assert {
    condition     = aws_iam_role.workloads["flux-sops"].permissions_boundary == "arn:aws:iam::342321351656:policy/lab/workloads/approved-workload-boundary"
    error_message = "Every role must require the fixed administrator-owned permissions boundary."
  }

  assert {
    condition = (
      length(jsondecode(aws_iam_role.workloads["flux-sops"].assume_role_policy).Statement) == 1 &&
      length(jsondecode(aws_iam_role.workloads["flux-sops"].assume_role_policy).Statement[0].Condition.StringEquals) == 2 &&
      jsondecode(aws_iam_role.workloads["flux-sops"].assume_role_policy).Statement[0].Principal.Federated == "arn:aws:iam::342321351656:oidc-provider/oidc.paleglyph.com" &&
      jsondecode(aws_iam_role.workloads["flux-sops"].assume_role_policy).Statement[0].Condition.StringEquals["oidc.paleglyph.com:aud"] == "sts.amazonaws.com" &&
      jsondecode(aws_iam_role.workloads["flux-sops"].assume_role_policy).Statement[0].Condition.StringEquals["oidc.paleglyph.com:sub"] == "system:serviceaccount:flux-system:sops-decryptor"
    )
    error_message = "Trust must require the one issuer, STS audience, and exact service-account subject."
  }

  assert {
    condition = (
      length(jsondecode(aws_iam_role_policy.workloads["flux-sops"].policy).Statement) == 1 &&
      jsondecode(aws_iam_role_policy.workloads["flux-sops"].policy).Statement[0].Action == ["kms:Decrypt"] &&
      jsondecode(aws_iam_role_policy.workloads["flux-sops"].policy).Statement[0].Resource == "arn:aws:kms:eu-west-2:342321351656:key/00000000-0000-0000-0000-000000000001"
    )
    error_message = "The policy template must allow only decrypt on the specifically resolved key."
  }

  assert {
    condition     = output.workload_identities["flux-sops"] == "system:serviceaccount:flux-system:sops-decryptor"
    error_message = "The identity output must map the logical role name to its exact Kubernetes subject."
  }
}

run "reject_wildcard_identity" {
  command = plan

  variables {
    config_file = "tests/fixtures/wildcard-identity.yaml"
  }

  expect_failures = [terraform_data.validate_config]
}

run "reject_unrecognized_permission" {
  command = plan

  variables {
    config_file = "tests/fixtures/unsupported-permission.yaml"
  }

  expect_failures = [terraform_data.validate_config]
}

run "reject_duplicate_identity" {
  command = plan

  variables {
    config_file = "tests/fixtures/duplicate-identity.yaml"
  }

  expect_failures = [terraform_data.validate_config]
}
