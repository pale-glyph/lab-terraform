resource "terraform_data" "validate_config" {
  input = filesha256("${path.module}/${var.config_file}")

  lifecycle {
    precondition {
      condition = try(
        local.config_is_map && toset(keys(local.config)) == toset(["roles"]),
        false
      )
      error_message = "Configuration must be a YAML mapping containing only a roles mapping."
    }

    precondition {
      condition     = try(local.roles_is_map && local.role_schema_valid, false)
      error_message = "Each role must have the documented fields, a unique DNS-label identity, and only supported kms-decrypt permissions on named lab keys."
    }

    precondition {
      condition     = length(distinct(local.role_names)) == length(local.role_names)
      error_message = "Role names derived from the mapping keys must be unique."
    }

    precondition {
      condition     = length(distinct(local.subjects)) == length(local.subjects)
      error_message = "Each Kubernetes namespace and service-account identity may be assigned to only one workload role."
    }
  }
}

data "aws_kms_alias" "approved" {
  for_each = local.kms_aliases

  name       = "alias/lab/${each.key}"
  depends_on = [terraform_data.validate_config]
}

resource "aws_iam_role" "workloads" {
  for_each = local.roles

  name                 = can(regex("^[a-z0-9][a-z0-9-]{0,47}$", each.key)) ? "lab-wi-${each.key}" : "lab-wi-invalid"
  path                 = "/lab/workloads/"
  description          = try(tostring(each.value.description), "Invalid role configuration")
  max_session_duration = 3600
  permissions_boundary = local.permissions_boundary_arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = local.oidc_provider_arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.oidc_condition_prefix}aud" = "sts.amazonaws.com"
          "${local.oidc_condition_prefix}sub" = "system:serviceaccount:${try(tostring(each.value.namespace), "")}:${try(tostring(each.value.service_account), "")}"
        }
      }
    }]
  })

  depends_on = [terraform_data.validate_config]
}

resource "aws_iam_role_policy" "workloads" {
  for_each = local.roles_with_permissions

  name = "workload-permissions"
  role = aws_iam_role.workloads[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      for permission in each.value.permissions : {
        Sid      = "Decrypt${replace(permission.key, "-", "")}"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = data.aws_kms_alias.approved[permission.key].target_key_arn
      }
    ]
  })

  depends_on = [terraform_data.validate_config]
}

output "workload_role_arns" {
  description = "Role ARNs indexed by the stable logical role name."
  value       = { for name, role in aws_iam_role.workloads : name => role.arn }
}

output "workload_identities" {
  description = "Exact Kubernetes service-account subjects indexed by logical role name."
  value = {
    for name, role in local.roles :
    name => "system:serviceaccount:${role.namespace}:${role.service_account}"
  }
}
