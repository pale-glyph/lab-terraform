locals {
  config = yamldecode(file("${path.module}/${var.config_file}"))
  roles  = try({ for role_name, role in local.config.roles : role_name => role }, {})

  expected_role_fields       = toset(["description", "namespace", "service_account", "permissions"])
  expected_permission_fields = toset(["type", "key"])

  config_is_map = can(keys(local.config)) && can(values(local.config))
  roles_is_map  = can(keys(local.config.roles)) && can(values(local.config.roles))

  role_schema_valid = local.roles_is_map && alltrue([
    for role_name, role in local.roles : try(
      toset(keys(role)) == local.expected_role_fields &&
      length(role.description) > 0 &&
      length(role.description) <= 256 &&
      can(regex("^[a-z0-9][a-z0-9-]{0,47}$", role_name)) &&
      can(regex("^[a-z0-9]([-a-z0-9]*[a-z0-9])?$", role.namespace)) &&
      length(role.namespace) <= 63 &&
      can(regex("^[a-z0-9]([-a-z0-9]*[a-z0-9])?$", role.service_account)) &&
      length(role.service_account) <= 63 &&
      length(role.permissions) == length(tolist(role.permissions)) &&
      alltrue([
        for permission in role.permissions : try(
          toset(keys(permission)) == local.expected_permission_fields &&
          permission.type == "kms-decrypt" &&
          can(regex("^[a-z0-9][a-z0-9-]{0,47}$", permission.key)),
          false
        )
      ]) &&
      length(distinct([for permission in role.permissions : jsonencode(permission)])) == length(role.permissions),
      false
    )
  ])

  role_names = [for role_name in try(keys(local.roles), []) : "lab-wi-${role_name}"]
  subjects = [
    for role in try(values(local.roles), []) :
    try("system:serviceaccount:${role.namespace}:${role.service_account}", "")
  ]

  kms_aliases = toset(flatten([
    for role in try(values(local.roles), []) : try([
      for permission in role.permissions : permission.key
      if try(permission.type == "kms-decrypt" && can(regex("^[a-z0-9][a-z0-9-]{0,47}$", permission.key)), false)
    ], [])
  ]))

  roles_with_permissions = {
    for role_name, role in try(local.roles, {}) : role_name => role
    if try(
      length(role.permissions) > 0 && alltrue([
        for permission in role.permissions :
        permission.type == "kms-decrypt" && can(regex("^[a-z0-9][a-z0-9-]{0,47}$", permission.key))
      ]),
      false
    )
  }

  permissions_boundary_arn = "arn:aws:iam::342321351656:policy/lab/workloads/approved-workload-boundary"
  oidc_provider_arn        = "arn:aws:iam::342321351656:oidc-provider/oidc.paleglyph.com"
  oidc_condition_prefix    = "oidc.paleglyph.com:"
}
