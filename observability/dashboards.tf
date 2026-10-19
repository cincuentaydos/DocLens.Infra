
resource "aws_cloudwatch_dashboard" "operations" {
  dashboard_name = "doclens-${var.environment}-operations"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6

        properties = {
          title  = "API Gateway - Requests / Errors"
          region = var.aws_region
          view   = "timeSeries"
          period = 300
          stat   = "Sum"

          metrics = [
            ["AWS/ApiGateway", "Count", "ApiId", data.terraform_remote_state.backend.outputs.api_id, "Stage", "$default"],
            ["AWS/ApiGateway", "4xx", "ApiId", data.terraform_remote_state.backend.outputs.api_id, "Stage", "$default"],
            ["AWS/ApiGateway", "5xx", "ApiId", data.terraform_remote_state.backend.outputs.api_id, "Stage", "$default"]
          ]
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6

        properties = {
          title  = "API Gateway - Latency p95"
          region = var.aws_region
          view   = "timeSeries"
          period = 300
          stat   = "p95"

          metrics = [
            ["AWS/ApiGateway", "Latency", "ApiId", data.terraform_remote_state.backend.outputs.api_id, "Stage", "$default"],
            ["AWS/ApiGateway", "IntegrationLatency", "ApiId", data.terraform_remote_state.backend.outputs.api_id, "Stage", "$default"]
          ]
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 6
        width  = 12
        height = 6

        properties = {
          title  = "Dead Letter Queues - Pending Messages"
          region = var.aws_region
          view   = "timeSeries"
          period = 60
          stat   = "Maximum"

          metrics = [
            for key, name in local.dlq_names :
            ["AWS/SQS", "ApproximateNumberOfMessagesVisible", "QueueName", name, { label = key }]
          ]
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 6
        width  = 12
        height = 6

        properties = {
          title  = "Step Functions - Failed Executions"
          region = var.aws_region
          view   = "timeSeries"
          period = 300
          stat   = "Sum"

          metrics = [
            for key, name in local.workflow_names :
            [
              "AWS/States",
              "ExecutionsFailed",
              "StateMachineArn",
              "arn:aws:states:${var.aws_region}:${var.expected_account_id}:stateMachine:${name}",
              { label = key }
            ]
          ]
        }
      }
    ]
  })
}
