provider "aws" {
  region = "eu-west-2"
}

resource "aws_s3_bucket" "terraform-state" {
  bucket              = "terraform-state-342321351656-eu-west-2-an"
  object_lock_enabled = false
  tags                = {}
  tags_all            = {}
  lifecycle {
    prevent_destroy = true
  }
}
