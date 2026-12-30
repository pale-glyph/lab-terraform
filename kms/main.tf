provider "aws" {
  region = "eu-west-2"
}

locals {
  config = yamldecode(file("${path.module}/config.yaml"))
}

resource "aws_kms_key" "keys" {
  for_each = local.config.keys

  description             = each.value.description
  enable_key_rotation     = true
  deletion_window_in_days = 30
  tags                    = { ManagedBy = "lab-terraform-kms" }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_kms_alias" "keys" {
  for_each = aws_kms_key.keys

  name          = "alias/lab/${each.key}"
  target_key_id = each.value.key_id
}
