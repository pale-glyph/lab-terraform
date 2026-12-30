locals {
  kms_subjects = {
    for event, subject in local.subjects : event => replace(subject, ":environment:DNS:", ":environment:KMS:")
  }
  kms_state = "${local.bucket}/state/kms"
}

resource "aws_iam_role" "kms" {
  for_each = local.kms_subjects
  name     = "lab-terraform-kms-${each.key}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        (each.key == "plan" ? "StringLike" : "StringEquals") = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = each.value
        }
      }
    }]
  })
}

output "kms_github_actions_variables" {
  value = {
    TF_PLAN_ROLE_ARN  = aws_iam_role.kms["plan"].arn
    TF_DRIFT_ROLE_ARN = aws_iam_role.kms["drift"].arn
    TF_APPLY_ROLE_ARN = aws_iam_role.kms["apply"].arn
  }
}

resource "aws_iam_role_policy" "kms" {
  for_each = aws_iam_role.kms
  role     = each.value.id
  name     = "kms-terraform"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat([
      {
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = local.bucket
      },
      {
        Effect   = "Allow"
        Action   = each.key == "apply" ? ["s3:GetObject", "s3:PutObject"] : ["s3:GetObject"]
        Resource = local.kms_state
      },
      {
        Effect   = "Allow"
        Action   = each.key == "apply" ? ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"] : ["s3:GetObject"]
        Resource = "${local.kms_state}.tflock"
      },
      {
        Effect   = "Allow"
        Action   = "kms:ListAliases"
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = concat([
          "kms:DescribeKey", "kms:GetKeyPolicy", "kms:GetKeyRotationStatus", "kms:ListResourceTags"
          ], each.key == "apply" ? [
          "kms:UpdateKeyDescription", "kms:EnableKeyRotation", "kms:CreateAlias"
        ] : [])
        Resource = "arn:aws:kms:eu-west-2:342321351656:key/*"
        Condition = {
          StringEquals = { "aws:ResourceTag/ManagedBy" = "lab-terraform-kms" }
        }
      },
      {
        Effect   = "Deny"
        Action   = "*"
        Resource = [aws_kms_key.dnssec.arn, "arn:aws:iam::*:*", "${local.bucket}/state/bootstrap", "${local.bucket}/state/bootstrap.tflock"]
      }
      ],
      [for statement in [
        {
          Effect = "Allow"
          Action = "kms:TagResource"
          # CreateKey can check tagging before a key ARN is available.
          Resource = "*"
          Condition = {
            StringEquals = {
              "aws:RequestedRegion"      = "eu-west-2"
              "aws:RequestTag/ManagedBy" = "lab-terraform-kms"
            }
            StringEqualsIfExists        = { "aws:ResourceAccount" = "342321351656" }
            "ForAllValues:StringEquals" = { "aws:TagKeys" = ["ManagedBy"] }
            Null                        = { "aws:ResourceTag/ManagedBy" = "true" }
          }
        },
        {
          Effect   = "Allow"
          Action   = ["kms:CreateKey"]
          Resource = "*"
          Condition = {
            StringEquals = {
              "aws:RequestedRegion"      = "eu-west-2"
              "aws:RequestTag/ManagedBy" = "lab-terraform-kms"
              "kms:KeySpec"              = "SYMMETRIC_DEFAULT"
              "kms:KeyUsage"             = "ENCRYPT_DECRYPT"
            }
          }
        },
        {
          Effect   = "Allow"
          Action   = "kms:CreateAlias"
          Resource = "arn:aws:kms:eu-west-2:342321351656:alias/lab/*"
        }
    ] : statement if each.key == "apply"])
  })
}
