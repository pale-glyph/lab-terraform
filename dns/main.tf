provider "aws" {
    profile = "terraform"
}

resource "aws_route53_zone" "paleglyph" {
  comment           = "HostedZone created by Route53 Registrar"
  delegation_set_id = null
  force_destroy     = null
  name              = "paleglyph.com"
  tags              = {}
  tags_all          = {}
}