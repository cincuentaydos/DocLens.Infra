
# ============================================================
# DocLens - Bedrock Runtime Observability
# ============================================================

locals {
  bedrock_runtime_alerts = {
    client_errors = {
      metric    = "InvocationClientErrors"
      threshold = 3
    }

    server_errors = {
      metric    = "InvocationServerErrors"
      threshold = 1
    }

    throttles = {
      metric    = "InvocationThrottles"
      threshold = 1
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "bedrock_runtime" {
  for_each = local.bedrock_runtime_alerts

  alarm_name = "doclens-${var.environment}-bedrock-${replace(each.key, "_", "-")}"

  alarm_description = "Bedrock runtime: ${each.value.metric} reached ${each.value.threshold} in 5 minutes."

  namespace   = "AWS/Bedrock"
  metric_name = each.value.metric

  # Sin ModelId para incluir todos los modelos y
  # errores ocurridos antes de identificar el modelo.

  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = each.value.threshold
  comparison_operator = "GreaterThanOrEqualToThreshold"

  treat_missing_data = "notBreaching"

  alarm_actions = [
    aws_sns_topic.operations.arn
  ]
}
