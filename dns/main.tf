provider "aws" {
  region = "eu-west-2"
}

resource "aws_route53_zone" "paleglyph" {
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