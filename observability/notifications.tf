
# SNS para notificaciones operativas de DocLens.
# Separado del SNS que usa Textract para el OCR.

resource "aws_sns_topic" "operations" {
  name = "doclens-ops-alerts-${var.environment}"
}

# Permisos necesarios para que CloudWatch publique
# notificaciones de las alarmas en este topic.

data "aws_iam_policy_document" "operations" {
  statement {
    sid    = "AllowAccountManagement"
    effect = "Allow"

    actions = [
      "SNS:Publish",
      "SNS:RemovePermission",
      "SNS:SetTopicAttributes",
      "SNS:DeleteTopic",
      "SNS:ListSubscriptionsByTopic",
      "SNS:GetTopicAttributes",
      "SNS:AddPermission",
      "SNS:Subscribe"
    ]
    resources = [aws_sns_topic.operations.arn]

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${var.expected_account_id}:root"]
    }
  }

  statement {
    sid    = "AllowCloudWatchPublish"
    effect = "Allow"

    actions   = ["SNS:Publish"]
    resources = [aws_sns_topic.operations.arn]

    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.expected_account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values = [
        "arn:aws:cloudwatch:${var.aws_region}:${var.expected_account_id}:alarm:doclens-${var.environment}-*"
      ]
    }
  }
}

resource "aws_sns_topic_policy" "operations" {
  arn    = aws_sns_topic.operations.arn
  policy = data.aws_iam_policy_document.operations.json
}

# Suscripciones por correo.
# Cada destinatario deberá confirmar la suscripción.

resource "aws_sns_topic_subscription" "operations_email" {
  for_each = var.alert_emails

  topic_arn = aws_sns_topic.operations.arn
  protocol  = "email"
  endpoint  = each.value

  depends_on = [aws_sns_topic_policy.operations]
}

output "operations_topic_arn" {
  value = aws_sns_topic.operations.arn
}
