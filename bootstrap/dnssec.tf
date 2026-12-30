provider "aws" {
  alias  = "dnssec"
  region = "us-east-1"
}

data "aws_caller_identity" "current" {}

resource "aws_kms_key" "dnssec" {
  provider                 = aws.dnssec
  description              = "DNSSEC signing for paleglyph.com"
  customer_master_key_spec = "ECC_NIST_P256"
  key_usage                = "SIGN_VERIFY"
  tags                     = { ManagedBy = "lab-terraform-bootstrap" }

  lifecycle {
    prevent_destroy = true
  }

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        Effect    = "Allow"
        Principal = { Service = "dnssec-route53.amazonaws.com" }
        Action    = ["kms:DescribeKey", "kms:GetPublicKey", "kms:Sign"]
        Resource  = "*"
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
            "aws:SourceArn"     = data.aws_route53_zone.dns.arn
          }
        }
      },
      {
        Effect    = "Allow"
        Principal = { Service = "dnssec-route53.amazonaws.com" }
        Action    = "kms:CreateGrant"
        Resource  = "*"
        Condition = {
          Bool = { "kms:GrantIsForAWSResource" = "true" }
        }
      }
    ]
  })
}

resource "aws_route53_key_signing_key" "dns" {
  hosted_zone_id             = data.aws_route53_zone.dns.zone_id
  key_management_service_arn = aws_kms_key.dnssec.arn
  name                       = "paleglyph_com"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_route53_hosted_zone_dnssec" "dns" {
  hosted_zone_id = aws_route53_key_signing_key.dns.hosted_zone_id

  lifecycle {
    prevent_destroy = true
  }
}

output "dnssec_ds_record" {
  description = "DS record for the paleglyph.com registrar"
  value       = aws_route53_key_signing_key.dns.ds_record
}

resource "aws_kms_alias" "dnssec" {
  provider = aws.dnssec

  name          = "alias/bootstrap/dnssec/paleglyph-com"
  target_key_id = aws_kms_key.dnssec.key_id
}
