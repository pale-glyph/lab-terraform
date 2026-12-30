provider "aws" {
  region = "eu-west-2"
}

locals {
  config = yamldecode(file("${path.module}/config.yaml"))
}

resource "aws_kms_alias" "keys" {
  for_each = local.config.keys

  name          = "alias/lab/${each.key}"
  target_key_id = each.value.arn

  lifecycle {
    prevent_destroy = true
  }
}
