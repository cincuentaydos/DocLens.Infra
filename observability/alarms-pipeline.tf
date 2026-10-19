
# ============================================================
# CloudWatch alarms - DocLens processing pipeline
# ============================================================

locals {
  dlq_names = {
    extraction = "doclens-extraction-trigger-dlq-${var.environment}"
    review     = "doclens-review-trigger-dlq-${var.environment}"
    kb_sync    = "doclens-kb-sync-trigger-dlq-${var.environment}"
  }

  workflow_names = {
    extraction = "doclens-document-extraction-${var.environment}"
    review     = "doclens-document-review-${var.environment}"
    kb_sync    = "doclens-document-kb-sync-${var.environment}"
  }

  eventbridge_rules = {
    guardduty_clean = "doclens-guardduty-clean-${var.environment}"
    reprocess       = "doclens-document-reprocess-${var.environment}"
    extracted       = "doclens-document-extracted-${var.environment}"
    approved        = "doclens-document-approved-${var.environment}"
  }

  workflow_failure_metrics = {
    for item in flatten([
      for key, name in local.workflow_names : [
        {
          id     = "${key}-failed"
          name   = name
          metric = "ExecutionsFailed"
        },
        {
          id     = "${key}-timeout"
          name   = name
          metric = "ExecutionsTimedOut"
        }
      ]
    ]) : item.id => item
  }
}

# ------------------------------------------------------------
# 1. Mensajes en DLQ
# ------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "dlq_messages" {
  for_each = local.dlq_names

  alarm_name        = "doclens-${var.environment}-${each.key}-dlq-messages"
  alarm_description = "An EventBridge event is waiting in the ${each.key} DLQ."

  namespace   = "AWS/SQS"
  metric_name = "ApproximateNumberOfMessagesVisible"

  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  dimensions = {
    QueueName = each.value
  }

  treat_missing_data = "notBreaching"

  alarm_actions = [aws_sns_topic.operations.arn]
}

# ------------------------------------------------------------
# 2. Errores y timeouts de Step Functions
# ------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "workflow_failures" {
  for_each = local.workflow_failure_metrics

  alarm_name        = "doclens-${var.environment}-workflow-${each.key}"
  alarm_description = "Workflow ${each.value.name}: ${each.value.metric}."

  namespace   = "AWS/States"
  metric_name = each.value.metric

  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  dimensions = {
    StateMachineArn = "arn:aws:states:${var.aws_region}:${var.expected_account_id}:stateMachine:${each.value.name}"
  }

  treat_missing_data = "notBreaching"

  alarm_actions = [aws_sns_topic.operations.arn]
}

# ------------------------------------------------------------
# 3. EventBridge no consigue escribir en una DLQ
# ------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "eventbridge_dlq_failure" {
  for_each = local.eventbridge_rules

  alarm_name        = "doclens-${var.environment}-eventbridge-${each.key}-dlq-failure"
  alarm_description = "EventBridge could not send a failed event to its DLQ."

  namespace   = "AWS/Events"
  metric_name = "InvocationsFailedToBeSentToDlq"

  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  dimensions = {
    RuleName = each.value
  }

  treat_missing_data = "notBreaching"

  alarm_actions = [aws_sns_topic.operations.arn]
}

# ------------------------------------------------------------
# 4. Fallo de notificación del SNS de Textract
# ------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "textract_sns_failure" {
  alarm_name        = "doclens-${var.environment}-textract-sns-failure"
  alarm_description = "Textract completion SNS notification delivery failed."

  namespace   = "AWS/SNS"
  metric_name = "NumberOfNotificationsFailed"

  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  dimensions = {
    TopicName = "doclens-textract-completion-${var.environment}"
  }

  treat_missing_data = "notBreaching"

  alarm_actions = [aws_sns_topic.operations.arn]
}

# ------------------------------------------------------------
# 5. Fallo de la Lambda puente de Textract
# ------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "textract_bridge_failure" {
  alarm_name        = "doclens-${var.environment}-textract-bridge-failure"
  alarm_description = "The Textract bridge Lambda has failed."

  namespace   = "AWS/Lambda"
  metric_name = "Errors"

  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  dimensions = {
    FunctionName = "doclens-textract-bridge-${var.environment}"
  }

  treat_missing_data = "notBreaching"

  alarm_actions = [aws_sns_topic.operations.arn]
}

# ------------------------------------------------------------
# 6. API Gateway HTTP API - errores 5xx
# ------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "api_5xx" {
  alarm_name        = "doclens-${var.environment}-api-5xx"
  alarm_description = "API Gateway returned HTTP 5xx errors."

  namespace   = "AWS/ApiGateway"
  metric_name = "5xx"

  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = var.environment == "prod" ? 5 : 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  dimensions = {
    ApiId = data.terraform_remote_state.backend.outputs.api_id
    Stage = "$default"
  }

  treat_missing_data = "notBreaching"

  alarm_actions = [aws_sns_topic.operations.arn]
}
