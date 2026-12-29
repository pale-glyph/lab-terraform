terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.92"
    }
  }
  backend "s3" {
    bucket = "terraform-state-342321351656-eu-west-2-an"
    key    = "state/lab"
    region = "eu-west-2"
  }

  required_version = ">= 1.2"
}
