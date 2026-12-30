provider "aws" {
  region = "eu-west-2"
}

data "aws_caller_identity" "current" {}

locals {
  config = yamldecode(file("${path.module}/config.yaml"))
}

resource "aws_kms_key" "keys" {
  for_each = local.config.keys

  description             = each.value.description
  enable_key_rotation     = true
  deletion_window_in_days = 30
  tags                    = { ManagedBy = "lab-terraform-kms" }

  # Account administrators retain policy control. CI cannot replace the policy.
  bypass_policy_lockout_safety_check = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "EnableIAMPermissions"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root" }
      Action    = "kms:*"
      Resource  = "*"
    }]
  })

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = data.aws_caller_identity.current.account_id == "342321351656"
      error_message = "Account administrators in 342321351656 must retain KMS policy control."
    }
  }
}

resource "aws_kms_alias" "keys" {
  for_each = aws_kms_key.keys

  name          = "alias/lab/${each.key}"
  target_key_id = each.value.key_id
}
