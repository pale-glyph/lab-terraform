locals {
  budget_arn = "arn:aws:budgets::${data.aws_caller_identity.current.account_id}:budget/lab-monthly"
}

resource "aws_sns_topic" "budget" {
  provider          = aws.dnssec
  name              = "lab-budget-alerts"
  kms_master_key_id = "alias/aws/sns"
}

resource "aws_sns_topic_policy" "budget" {
  provider = aws.dnssec
  arn      = aws_sns_topic.budget.arn
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "budgets.amazonaws.com" }
      Action    = "sns:Publish"
      Resource  = aws_sns_topic.budget.arn
      Condition = {
        StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
        ArnLike      = { "aws:SourceArn" = local.budget_arn }
      }
    }]
  })
}

resource "aws_budgets_budget" "monthly" {
  provider = aws.dnssec

  name         = "lab-monthly"
  budget_type  = "COST"
  limit_amount = "15"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  dynamic "notification" {
    for_each = {
      early    = { type = "ACTUAL", percent = 50 }
      limit    = { type = "ACTUAL", percent = 100 }
      forecast = { type = "FORECASTED", percent = 100 }
    }
    content {
      comparison_operator       = "GREATER_THAN"
      threshold                 = notification.value.percent
      threshold_type            = "PERCENTAGE"
      notification_type         = notification.value.type
      subscriber_sns_topic_arns = [aws_sns_topic.budget.arn]
    }
  }

  depends_on = [aws_sns_topic_policy.budget]
}

resource "aws_iam_role" "budget" {
  name = "lab-budget-action"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "budgets.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = {
        StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
      }
    }]
  })
}

resource "aws_iam_policy" "freeze_keys" {
  name = "lab-budget-freeze-new-keys"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Deny"
      Action   = "kms:CreateKey"
      Resource = "*"
    }]
  })
}

resource "aws_iam_role_policy" "budget" {
  role = aws_iam_role.budget.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "iam:ListAttachedRolePolicies"
      Resource = aws_iam_role.kms["apply"].arn
      }, {
      Effect    = "Allow"
      Action    = ["iam:AttachRolePolicy", "iam:DetachRolePolicy"]
      Resource  = aws_iam_role.kms["apply"].arn
      Condition = { ArnEquals = { "iam:PolicyARN" = aws_iam_policy.freeze_keys.arn } }
    }]
  })
}

resource "aws_budgets_budget_action" "freeze_keys" {
  provider = aws.dnssec

  budget_name        = aws_budgets_budget.monthly.name
  action_type        = "APPLY_IAM_POLICY"
  approval_model     = "AUTOMATIC"
  execution_role_arn = aws_iam_role.budget.arn
  notification_type  = "ACTUAL"

  action_threshold {
    action_threshold_type  = "PERCENTAGE"
    action_threshold_value = 80
  }

  definition {
    iam_action_definition {
      policy_arn = aws_iam_policy.freeze_keys.arn
      roles      = [aws_iam_role.kms["apply"].name]
    }
  }

  subscriber {
    subscription_type = "SNS"
    address           = aws_sns_topic.budget.arn
  }

  depends_on = [aws_iam_role_policy.budget]
}

output "budget_alert_topic_arn" {
  value = aws_sns_topic.budget.arn
}
