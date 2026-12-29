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

resource "aws_route53_record" "paleglyph_wildcard_lab_2" {
  health_check_id = null
  name            = "*.lab-2.paleglyph.com"
  records         = ["51.195.138.64"]
  ttl             = 300
  type            = "A"
  zone_id         = aws_route53_zone.paleglyph.zone_id
}

resource "aws_route53_record" "paleglyph_lab" {
  health_check_id = null
  name            = "lab.paleglyph.com"
  records         = ["vps-ea657f5b.vps.ovh.net"]
  ttl             = 300
  type            = "CNAME"
  zone_id         = aws_route53_zone.paleglyph.zone_id
}

resource "aws_route53_record" "paleglyph_wildcard_lab" {
  health_check_id = null  
  name            = "*.lab.paleglyph.com"
  records         = ["vps-ea657f5b.vps.ovh.net"]
  ttl             = 300
  type            = "CNAME"
  zone_id         = aws_route53_zone.paleglyph.zone_id
}
