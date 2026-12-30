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
        Effect    = "Deny"
        NotAction = each.key == "apply" ? "kms:CreateAlias" : "kms:ListAliases"
        Resource  = "arn:aws:kms:*:*:key/*"
      },
      {
        Effect   = "Deny"
        Action   = "kms:CreateKey"
        Resource = "*"
      },
      {
        Effect   = "Deny"
        Action   = "*"
        Resource = [aws_kms_key.dnssec.arn, "arn:aws:iam::*:*", "${local.bucket}/state/bootstrap", "${local.bucket}/state/bootstrap.tflock"]
      }
      ],
      [for name, key in aws_kms_key.workload : {
        Effect = "Allow"
        Action = "kms:CreateAlias"
        Resource = [
          key.arn,
          "arn:aws:kms:eu-west-2:${data.aws_caller_identity.current.account_id}:alias/lab/${name}"
        ]
      } if each.key == "apply"]
    )
  })
}
