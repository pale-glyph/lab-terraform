resource "aws_cloudwatch_log_group" "dns_queries" {
  provider = aws.dnssec

  #checkov:skip=CKV_AWS_338:Seven-day retention limits DNS query metadata exposure while retaining enough data for operational troubleshooting.
  #checkov:skip=CKV_AWS_158:CloudWatch Logs encrypts this short-lived operational log at rest by default; a dedicated customer-managed key is not warranted.
  name              = "/aws/route53/paleglyph.com"
  retention_in_days = 7
}

resource "aws_cloudwatch_log_resource_policy" "dns_queries" {
  provider = aws.dnssec

  policy_name = "paleglyph-dns-queries"
  policy_document = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "route53.amazonaws.com" }
      Action    = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource  = "${aws_cloudwatch_log_group.dns_queries.arn}:*"
      Condition = {
        StringEquals = {
          "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          "aws:SourceArn"     = data.aws_route53_zone.dns.arn
        }
      }
    }]
  })
}

resource "aws_route53_query_log" "dns" {
  provider = aws.dnssec

  zone_id                  = data.aws_route53_zone.dns.zone_id
  cloudwatch_log_group_arn = aws_cloudwatch_log_group.dns_queries.arn

  depends_on = [aws_cloudwatch_log_resource_policy.dns_queries]
}

resource "aws_sns_topic" "dnssec" {
  provider          = aws.dnssec
  name              = "paleglyph-dnssec-alerts"
  kms_master_key_id = "alias/aws/sns"
}

resource "aws_cloudwatch_metric_alarm" "dnssec" {
  provider = aws.dnssec
  for_each = toset(["DNSSECInternalFailure", "DNSSECKeySigningKeysNeedingAction"])

  alarm_name          = "paleglyph.com-${each.key}"
  namespace           = "AWS/Route53"
  metric_name         = each.key
  dimensions          = { HostedZoneId = data.aws_route53_zone.dns.zone_id }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  treat_missing_data  = "missing"
  alarm_actions       = [aws_sns_topic.dnssec.arn]
}

output "dnssec_alert_topic_arn" {
  value = aws_sns_topic.dnssec.arn
}
