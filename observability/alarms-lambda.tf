
# ============================================================
# DocLens - Lambda Observability
# ============================================================

locals {
  lambda_functions = {
    api             = "doclens-api-${var.environment}"
    extraction      = "doclens-extraction-worker-${var.environment}"
    textract_bridge = "doclens-textract-bridge-${var.environment}"
    review          = "doclens-review-worker-${var.environment}"
    sync            = "doclens-sync-worker-${var.environment}"
  }

  # Textract Bridge ya tiene una alarma de errores.
  lambda_error_functions = {
    for key, name in local.lambda_functions :
    key => name
    if key != "textract_bridge"
  }
}

# ------------------------------------------------------------
# 1. Errores en las Lambdas
# ------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "lambda_errors" {
  for_each = local.lambda_error_functions

  alarm_name = "doclens-${var.environment}-lambda-${each.key}-errors"

  alarm_description = "Lambda ${each.value} has execution errors."

  namespace   = "AWS/Lambda"
  metric_name = "Errors"

  dimensions = {
    FunctionName = each.value
  }

  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  treat_missing_data = "notBreaching"

  alarm_actions = [
    aws_sns_topic.operations.arn
  ]
}

# ------------------------------------------------------------
# 2. Throttling en las cinco Lambdas
# ------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "lambda_throttles" {
  for_each = local.lambda_functions

  alarm_name = "doclens-${var.environment}-lambda-${each.key}-throttles"

  alarm_description = "Lambda ${each.value} has throttled invocations."

  namespace   = "AWS/Lambda"
  metric_name = "Throttles"

  dimensions = {
    FunctionName = each.value
  }

  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  treat_missing_data = "notBreaching"

  alarm_actions = [
    aws_sns_topic.operations.arn
  ]
}
