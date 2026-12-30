provider "aws" {
  region = "eu-west-2"
}

resource "aws_route53_zone" "paleglyph" {
  #checkov:skip=CKV2_AWS_38:Bootstrap manages signing in bootstrap/dnssec.tf via aws_route53_hosted_zone_dnssec.dns in separate state.
  #checkov:skip=CKV2_AWS_39:Bootstrap manages aws_route53_query_log.dns in bootstrap/dns-monitoring.tf.
  comment           = "HostedZone created by Route53 Registrar"
  delegation_set_id = null
  force_destroy     = null
  name              = "paleglyph.com"
  tags              = {}
  tags_all          = {}
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_route53_record" "records" {
  for_each = local.config.records

  zone_id = aws_route53_zone.paleglyph.zone_id
  name    = each.value.name == "@" ? local.config.zone : "${each.value.name}.${local.config.zone}"
  type    = each.value.type
  ttl     = each.value.ttl
  records = each.value.values
}
