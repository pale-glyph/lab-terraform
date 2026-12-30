mock_provider "aws" {}

mock_provider "aws" {
  alias = "dnssec"
}

mock_provider "aws" {
  alias = "use1"
}

run "reject_out_of_range_error_cache_ttl" {
  command = plan

  variables {
    oidc_error_caching_min_ttl_seconds = 61
  }

  expect_failures = [var.oidc_error_caching_min_ttl_seconds]
}
