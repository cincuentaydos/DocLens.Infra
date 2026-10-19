# ============================================================
# DocLens - Platform observability
# Aurora Serverless v2 + GuardDuty
# ============================================================

locals {
  guardduty_alerts = {
    infected = {
      metric = "InfectedScanCount"
      reason = null
    }

    failed = {
      metric = "FailedScanCount"
      reason = null
    }

    skipped_unsupported = {
      metric = "SkippedScanCount"
      reason = "Unsupported"
    }

    skipped_permissions = {
      metric = "SkippedScanCount"
      reason = "MissingPermissions"
    }
  }
}

# ------------------------------------------------------------
# Aurora - Capacidad elevada durante 10 minutos
# ------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "aurora_acu_high" {
  alarm_name        = "doclens-${var.environment}-aurora-acu-high"
  alarm_description = "Aurora ACU utilization >= 85% for 10 minutes."

  namespace   = "AWS/RDS"
  metric_name = "ACUUtilization"

  dimensions = {
    DBInstanceIdentifier = var.aurora_instance_id
  }

  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2
  datapoints_to_alarm = 2

  threshold           = 85
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"

  alarm_actions = [aws_sns_topic.operations.arn]
}

# ------------------------------------------------------------
# GuardDuty - Malware, fallos y análisis omitidos
# ------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "guardduty_scan" {
  for_each = local.guardduty_alerts

  alarm_name        = "doclens-${var.environment}-guardduty-${replace(each.key, "_", "-")}"
  alarm_description = "GuardDuty scan alert: ${each.key}."

  namespace   = "AWS/GuardDuty/MalwareProtection"
  metric_name = each.value.metric

  dimensions = merge(
    {
      "Malware Protection Plan Id" = var.guardduty_plan_id
      "Resource Name"              = data.terraform_remote_state.infra.outputs.document_bucket_id
    },
    each.value.reason == null ? {} : {
      "Skipped Reason" = each.value.reason
    }
  )

  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  treat_missing_data = "notBreaching"

  alarm_actions = [aws_sns_topic.operations.arn]
}