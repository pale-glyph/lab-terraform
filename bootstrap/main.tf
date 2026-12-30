provider "aws" {
  region = "eu-west-2"
}

data "aws_route53_zone" "dns" {
  name         = "paleglyph.com."
  private_zone = false
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

locals {
  subject_prefix = "repo:pale-glyph@207222087/lab-terraform@1516845934:environment:DNS:event_name"
  subjects = {
    plan  = "${local.subject_prefix}:pull_request:ref:refs/pull/*/merge"
    drift = "${local.subject_prefix}:schedule:ref:refs/heads/main"
    apply = "${local.subject_prefix}:push:ref:refs/heads/main"
  }
  bucket = "arn:aws:s3:::terraform-state-342321351656-eu-west-2-an"
  state  = "${local.bucket}/state/lab"
}

resource "aws_iam_role" "dns" {
  for_each = local.subjects
  name     = "lab-terraform-dns-${each.key}"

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

resource "aws_iam_role_policy" "dns" {
  for_each = aws_iam_role.dns
  role     = each.value.id
  name     = "dns-terraform"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = local.bucket
      },
      {
        Effect   = "Allow"
        Action   = each.key == "apply" ? ["s3:GetObject", "s3:PutObject"] : ["s3:GetObject"]
        Resource = local.state
      },
      {
        Effect   = "Allow"
        Action   = each.key == "apply" ? ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"] : ["s3:GetObject"]
        Resource = "${local.state}.tflock"
      },
      {
        Effect = "Allow"
        Action = concat([
          "route53:GetHostedZone",
          "route53:ListTagsForResource",
          "route53:ListResourceRecordSets"
        ], each.key == "apply" ? ["route53:ChangeResourceRecordSets"] : [])
        Resource = data.aws_route53_zone.dns.arn
      },
      {
        Effect   = "Allow"
        Action   = ["route53:GetChange"]
        Resource = "arn:aws:route53:::change/*"
      },
      {
        Effect   = "Deny"
        Action   = "*"
        Resource = ["arn:aws:iam::*:*", "${local.bucket}/state/bootstrap", "${local.bucket}/state/bootstrap.tflock"]
      }
    ]
  })
}

output "github_actions_variables" {
  value = {
    TF_PLAN_ROLE_ARN  = aws_iam_role.dns["plan"].arn
    TF_DRIFT_ROLE_ARN = aws_iam_role.dns["drift"].arn
    TF_APPLY_ROLE_ARN = aws_iam_role.dns["apply"].arn
  }
}
