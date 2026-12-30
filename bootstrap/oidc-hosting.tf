provider "aws" {
  alias  = "use1"
  region = "us-east-1"
}

locals {
  oidc_hostname      = "oidc.paleglyph.com"
  oidc_document_keys = [".well-known/openid-configuration", "openid/v1/jwks"]
}

variable "oidc_cache_default_ttl_seconds" {
  description = "Default CloudFront cache lifetime for OIDC documents."
  type        = number
  default     = 60

  validation {
    condition     = var.oidc_cache_default_ttl_seconds >= 0 && var.oidc_cache_default_ttl_seconds <= 300
    error_message = "The OIDC default cache TTL must be between 0 and 300 seconds."
  }
}

variable "oidc_cache_max_ttl_seconds" {
  description = "Maximum CloudFront cache lifetime for OIDC documents."
  type        = number
  default     = 300

  validation {
    condition     = var.oidc_cache_max_ttl_seconds >= var.oidc_cache_default_ttl_seconds && var.oidc_cache_max_ttl_seconds <= 3600
    error_message = "The OIDC maximum cache TTL must be at least the default TTL and no more than 3600 seconds."
  }
}

variable "oidc_error_caching_min_ttl_seconds" {
  description = "CloudFront minimum error-cache lifetime for missing or denied OIDC paths."
  type        = number
  default     = 5

  validation {
    condition     = var.oidc_error_caching_min_ttl_seconds >= 0 && var.oidc_error_caching_min_ttl_seconds <= 60
    error_message = "The OIDC error-cache TTL must be between 0 and 60 seconds."
  }
}

resource "aws_s3_bucket" "oidc" {
  #checkov:skip=CKV_AWS_144:This public discovery bucket is recoverable from its version history; cross-region replication would add a second bucket and ongoing replication costs without a required DR target.
  #checkov:skip=CKV2_AWS_62:No event consumer exists for these two manually published public documents.
  #checkov:skip=CKV_AWS_145:Public discovery documents use the existing explicit SSE-S3 design; a customer-managed KMS key adds no needed access boundary.
  #checkov:skip=CKV_AWS_18:There is no dedicated access-log bucket; server access logs would duplicate public request metadata and add storage cost.
  bucket        = "paleglyph-oidc-discovery-${data.aws_caller_identity.current.account_id}"
  force_destroy = false

  lifecycle {
    prevent_destroy = true
  }

  tags = {
    Name      = "paleglyph-oidc-discovery"
    ManagedBy = "terraform-bootstrap"
  }
}

resource "aws_s3_bucket_public_access_block" "oidc" {
  bucket                  = aws_s3_bucket.oidc.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "oidc" {
  bucket = aws_s3_bucket.oidc.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "oidc" {
  bucket = aws_s3_bucket.oidc.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "oidc" {
  bucket = aws_s3_bucket.oidc.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "oidc" {
  bucket = aws_s3_bucket.oidc.id

  rule {
    id     = "retain-noncurrent-oidc-documents"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 3650
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_cloudfront_origin_access_control" "oidc" {
  name                              = "paleglyph-oidc-discovery"
  description                       = "Signed CloudFront access to the OIDC discovery bucket."
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_acm_certificate" "oidc" {
  provider          = aws.use1
  domain_name       = local.oidc_hostname
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "oidc_certificate_validation" {
  for_each = toset([local.oidc_hostname])

  zone_id = data.aws_route53_zone.dns.zone_id
  name    = one(aws_acm_certificate.oidc.domain_validation_options).resource_record_name
  type    = one(aws_acm_certificate.oidc.domain_validation_options).resource_record_type
  ttl     = 60
  records = [one(aws_acm_certificate.oidc.domain_validation_options).resource_record_value]
}

resource "aws_acm_certificate_validation" "oidc" {
  provider        = aws.use1
  certificate_arn = aws_acm_certificate.oidc.arn

  validation_record_fqdns = [
    for record in aws_route53_record.oidc_certificate_validation : record.fqdn
  ]
}

resource "aws_cloudfront_cache_policy" "oidc" {
  name        = "paleglyph-oidc-short-cache"
  comment     = "Short-lived caching for independently published OIDC documents."
  min_ttl     = 0
  default_ttl = var.oidc_cache_default_ttl_seconds
  max_ttl     = var.oidc_cache_max_ttl_seconds

  parameters_in_cache_key_and_forwarded_to_origin {
    enable_accept_encoding_gzip   = true
    enable_accept_encoding_brotli = true

    cookies_config {
      cookie_behavior = "none"
    }

    headers_config {
      header_behavior = "none"
    }

    query_strings_config {
      query_string_behavior = "none"
    }
  }
}

resource "aws_cloudfront_distribution" "oidc" {
  #checkov:skip=CKV_AWS_305:The root path intentionally serves no document; this origin exposes only the two exact OIDC metadata paths.
  #checkov:skip=CKV_AWS_374:OIDC metadata must be globally reachable by relying parties; restricting viewer geography would break issuer discovery.
  #checkov:skip=CKV_AWS_310:There is one private S3 origin and no second origin to fail over to; S3 and CloudFront provide the intended hosting availability.
  #checkov:skip=CKV_AWS_68:This distribution serves fixed public JSON over HTTPS with GET/HEAD only and has no user-controlled content or dynamic application to protect with WAF.
  #checkov:skip=CKV_AWS_86:No access-log destination is provisioned; logging public metadata requests would add storage cost and retain client request metadata.
  #checkov:skip=CKV2_AWS_47:There is no attached WAF because this static public JSON origin has no dynamic application surface.
  #checkov:skip=CKV2_AWS_32:The origin serves fixed public JSON over HTTPS with no browser UI or user-supplied content, so a response headers policy is not needed.
  enabled         = true
  is_ipv6_enabled = true
  comment         = "Public OIDC discovery hosting for paleglyph.com."
  aliases         = [local.oidc_hostname]
  price_class     = "PriceClass_100"
  http_version    = "http2and3"

  origin {
    domain_name              = aws_s3_bucket.oidc.bucket_regional_domain_name
    origin_id                = "oidc-discovery-s3"
    origin_access_control_id = aws_cloudfront_origin_access_control.oidc.id
  }

  default_cache_behavior {
    target_origin_id       = "oidc-discovery-s3"
    viewer_protocol_policy = "https-only"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    cache_policy_id        = aws_cloudfront_cache_policy.oidc.id
  }

  ordered_cache_behavior {
    path_pattern           = ".well-known/openid-configuration"
    target_origin_id       = "oidc-discovery-s3"
    viewer_protocol_policy = "https-only"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    cache_policy_id        = aws_cloudfront_cache_policy.oidc.id
  }

  ordered_cache_behavior {
    path_pattern           = "openid/v1/jwks"
    target_origin_id       = "oidc-discovery-s3"
    viewer_protocol_policy = "https-only"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    cache_policy_id        = aws_cloudfront_cache_policy.oidc.id
  }

  custom_error_response {
    error_code            = 403
    error_caching_min_ttl = var.oidc_error_caching_min_ttl_seconds
  }

  custom_error_response {
    error_code            = 404
    error_caching_min_ttl = var.oidc_error_caching_min_ttl_seconds
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate_validation.oidc.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }
}

resource "aws_s3_bucket_policy" "oidc" {
  bucket = aws_s3_bucket.oidc.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowCloudFrontReadOnlyIntendedDocuments"
        Effect    = "Allow"
        Principal = { Service = "cloudfront.amazonaws.com" }
        Action    = ["s3:GetObject"]
        Resource  = [for key in local.oidc_document_keys : "${aws_s3_bucket.oidc.arn}/${key}"]
        Condition = {
          StringEquals = {
            "AWS:SourceArn" = aws_cloudfront_distribution.oidc.arn
          }
        }
      },
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = { AWS = "*" }
        Action    = ["s3:*"]
        Resource  = [aws_s3_bucket.oidc.arn, "${aws_s3_bucket.oidc.arn}/*"]
        Condition = {
          Bool = {
            "aws:SecureTransport" = "false"
          }
        }
      }
    ]
  })
}

resource "aws_route53_record" "oidc_alias_a" {
  zone_id = data.aws_route53_zone.dns.zone_id
  name    = local.oidc_hostname
  type    = "A"

  alias {
    name                   = aws_cloudfront_distribution.oidc.domain_name
    zone_id                = aws_cloudfront_distribution.oidc.hosted_zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "oidc_alias_aaaa" {
  zone_id = data.aws_route53_zone.dns.zone_id
  name    = local.oidc_hostname
  type    = "AAAA"

  alias {
    name                   = aws_cloudfront_distribution.oidc.domain_name
    zone_id                = aws_cloudfront_distribution.oidc.hosted_zone_id
    evaluate_target_health = false
  }
}

resource "aws_iam_policy" "oidc_publisher" {
  name        = "paleglyph-oidc-document-publisher"
  description = "Publish and recover versions of only the OIDC discovery and JWKS objects."
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadWriteOnlyIntendedDocuments"
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:GetObjectVersion", "s3:PutObject"]
        Resource = [for key in local.oidc_document_keys : "${aws_s3_bucket.oidc.arn}/${key}"]
      },
      {
        Sid      = "ListVersionsOnlyForIntendedDocumentPrefixes"
        Effect   = "Allow"
        Action   = ["s3:ListBucketVersions"]
        Resource = [aws_s3_bucket.oidc.arn]
        Condition = {
          StringLike = {
            "s3:prefix" = local.oidc_document_keys
          }
        }
      }
    ]
  })
}

resource "aws_iam_policy" "oidc_invalidation" {
  name        = "paleglyph-oidc-cloudfront-invalidation"
  description = "Allow invalidation requests only for the OIDC CloudFront distribution."
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["cloudfront:CreateInvalidation"]
      Resource = aws_cloudfront_distribution.oidc.arn
    }]
  })
}

output "oidc_issuer_url" {
  description = "Future OIDC issuer URL; it is not functional until metadata is published."
  value       = "https://${local.oidc_hostname}"
}

output "oidc_bucket_name" {
  description = "Private S3 bucket containing the two separately published OIDC documents."
  value       = aws_s3_bucket.oidc.id
}

output "oidc_cloudfront_distribution_id" {
  description = "CloudFront distribution ID for verification and narrowly scoped invalidation."
  value       = aws_cloudfront_distribution.oidc.id
}

output "oidc_cloudfront_domain_name" {
  description = "CloudFront distribution domain name."
  value       = aws_cloudfront_distribution.oidc.domain_name
}

output "oidc_required_object_paths" {
  description = "Only these object paths are readable through the CloudFront origin."
  value       = local.oidc_document_keys
}

output "oidc_publisher_policy_arn" {
  description = "Unattached IAM policy to assign only to the dedicated human publisher role."
  value       = aws_iam_policy.oidc_publisher.arn
}

output "oidc_invalidation_policy_arn" {
  description = "Unattached IAM policy for optional invalidation by the dedicated human publisher role."
  value       = aws_iam_policy.oidc_invalidation.arn
}
