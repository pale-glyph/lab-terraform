# __generated__ by Terraform
# Please review these resources and move them into your main configuration files.

# __generated__ by Terraform
resource "aws_route53_record" "paleglyph_taps_api" {
  health_check_id                  = null
  name                             = "api.taps.paleglyph.com"
  records                          = ["ec2-13-42-103-120.eu-west-2.compute.amazonaws.com"]
  ttl                              = 300
  type                             = "CNAME"
  zone_id                          = "Z00494599PHB400BO7UU"
}

# __generated__ by Terraform
resource "aws_route53_record" "paleglyph_taps_mobile" {
  health_check_id                  = null
  name                             = "mobile.taps.paleglyph.com"
  records                          = ["ec2-13-42-103-120.eu-west-2.compute.amazonaws.com"]
  ttl                              = 300
  type                             = "CNAME"
  zone_id                          = "Z00494599PHB400BO7UU"
}

# __generated__ by Terraform
resource "aws_route53_record" "paleglyph_wildcard_lab_2" {
  health_check_id                  = null
  name                             = "*.lab-2.paleglyph.com"
  records                          = ["51.195.138.64"]
  ttl                              = 300
  type                             = "A"
  zone_id                          = "Z00494599PHB400BO7UU"
}

# __generated__ by Terraform
resource "aws_route53_record" "paleglyph_lab" {
  health_check_id                  = null
  name                             = "lab.paleglyph.com"
  records                          = ["vps-ea657f5b.vps.ovh.net"]
  ttl                              = 300
  type                             = "CNAME"
  zone_id                          = "Z00494599PHB400BO7UU"
}

# __generated__ by Terraform
resource "aws_route53_record" "paleglyph_wildcard_lab" {
  health_check_id                  = null
  name                             = "lab.paleglyph.com"
  records                          = ["vps-ea657f5b.vps.ovh.net"]
  ttl                              = 300
  type                             = "CNAME"
  zone_id                          = "Z00494599PHB400BO7UU"
}

# __generated__ by Terraform
resource "aws_route53_record" "paleglyph_taps" {
  health_check_id                  = null
  name                             = "taps.paleglyph.com"
  records                          = ["ec2-13-42-103-120.eu-west-2.compute.amazonaws.com"]
  ttl                              = 300
  type                             = "CNAME"
  zone_id                          = "Z00494599PHB400BO7UU"
}
