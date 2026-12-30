locals {
  config = yamldecode(file("${path.module}/workload-keys.yaml"))
}

resource "aws_kms_key" "workload" {
  for_each = local.config.keys

  customer_master_key_spec = "SYMMETRIC_DEFAULT"
  key_usage                = "ENCRYPT_DECRYPT"
  multi_region             = false
  description              = each.value.description
  enable_key_rotation      = true
  deletion_window_in_days  = 30
  tags                     = { ManagedBy = "lab-terraform-kms" }

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "EnableIAMPermissions"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root" }
      Action    = "kms:*"
      Resource  = "*"
    }]
  })

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = !contains(aws_iam_role.kms["apply"].managed_policy_arns, aws_iam_policy.freeze_keys.arn)
      error_message = "The monthly budget freeze is active. Defer workload key changes."
    }
  }
}

output "workload_key_arns" {
  value = { for name, key in aws_kms_key.workload : name => key.arn }
}
