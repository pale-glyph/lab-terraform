terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.92"
    }
  }

  backend "s3" {
    bucket       = "terraform-state-342321351656-eu-west-2-an"
    key          = "state/workload-identity"
    region       = "eu-west-2"
    use_lockfile = true
  }

  required_version = ">= 1.10.0, < 2.0.0"
}
