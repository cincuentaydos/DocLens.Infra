
resource "aws_cloudwatch_dashboard" "operations" {
  dashboard_name = "doclens-${var.environment}-operations"

  dashboard_body = jsonencode({
    widgets = [

      # ======================================================
      # 1. API Gateway - Requests / Errors
      # ======================================================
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

      # ======================================================
      # 2. API Gateway - Latency
      # ======================================================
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

      # ======================================================
      # 3. Dead Letter Queues
      # ======================================================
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

      # ======================================================
      # 4. Step Functions - Failures
      # ======================================================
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
      },

      # ======================================================
      # 5. CloudFront - Requests
      # ======================================================
      {
        type   = "metric"
        x      = 0
        y      = 12
        width  = 12
        height = 6

        properties = {
          title  = "CloudFront - Requests"
          region = "us-east-1"
          view   = "timeSeries"
          period = 300
          stat   = "Sum"

          metrics = [
            [
              "AWS/CloudFront",
              "Requests",
              "DistributionId",
              "EIM2MZ6HBUF2Q",
              "Region",
              "Global"
            ]
          ]
        }
      },

      # ======================================================
      # 6. CloudFront - HTTP Error Rates
      # ======================================================
      {
        type   = "metric"
        x      = 12
        y      = 12
        width  = 12
        height = 6

        properties = {
          title  = "CloudFront - HTTP Error Rates (%)"
          region = "us-east-1"
          view   = "timeSeries"
          period = 300
          stat   = "Average"

          metrics = [
            [
              "AWS/CloudFront",
              "4xxErrorRate",
              "DistributionId",
              "EIM2MZ6HBUF2Q",
              "Region",
              "Global",
              { label = "4xx (%)" }
            ],
            [
              "AWS/CloudFront",
              "5xxErrorRate",
              "DistributionId",
              "EIM2MZ6HBUF2Q",
              "Region",
              "Global",
              { label = "5xx (%)" }
            ]
          ]
        }
      },

      # ======================================================
      # 7. AWS WAF - Allowed / Blocked Requests
      # ======================================================
      {
        type   = "metric"
        x      = 0
        y      = 18
        width  = 12
        height = 6

        properties = {
          title  = "AWS WAF - Allowed / Blocked Requests"
          region = "us-east-1"
          view   = "timeSeries"
          period = 300
          stat   = "Sum"

          metrics = [
            [
              "AWS/WAFV2",
              "AllowedRequests",
              "WebACL",
              "doclens-cloudfront-${var.environment}",
              "Rule",
              "ALL",
              { label = "Allowed" }
            ],
            [
              "AWS/WAFV2",
              "BlockedRequests",
              "WebACL",
              "doclens-cloudfront-${var.environment}",
              "Rule",
              "ALL",
              { label = "Blocked" }
            ]
          ]
        }
      },

      # ======================================================
      # 8. Bedrock - Model Invocations
      # ======================================================
      {
        type   = "metric"
        x      = 12
        y      = 18
        width  = 12
        height = 6

        properties = {
          title  = "Amazon Bedrock - Model Invocations"
          region = var.aws_region
          view   = "timeSeries"
          period = 300
          stat   = "Sum"

          metrics = [
            [
              "AWS/Bedrock",
              "Invocations",
              "ModelId",
              "eu.anthropic.claude-haiku-4-5-20251001-v1:0",
              { label = "Claude Haiku 4.5" }
            ],
            [
              "AWS/Bedrock",
              "Invocations",
              "ModelId",
              "arn:aws:bedrock:${var.aws_region}::foundation-model/amazon.titan-embed-text-v2:0",
              { label = "Titan Embeddings V2" }
            ]
          ]
        }
      },

      # ======================================================
      # 9. Bedrock - Errors / Throttling
      # ======================================================
      {
        type   = "metric"
        x      = 0
        y      = 24
        width  = 24
        height = 6

        properties = {
          title  = "Amazon Bedrock - Errors / Throttling"
          region = var.aws_region
          view   = "timeSeries"
          period = 300
          stat   = "Sum"

          metrics = [
            ["AWS/Bedrock", "InvocationClientErrors", { label = "Client Errors" }],
            ["AWS/Bedrock", "InvocationServerErrors", { label = "Server Errors" }],
            ["AWS/Bedrock", "InvocationThrottles", { label = "Throttles" }]
          ]
        }
      },

      # ======================================================
      # 10. Lambda - Invocations
      # ======================================================
      {
        type   = "metric"
        x      = 0
        y      = 30
        width  = 12
        height = 6

        properties = {
          title  = "Lambda - Invocations"
          region = var.aws_region
          view   = "timeSeries"
          period = 300
          stat   = "Sum"

          metrics = [
            for key, name in local.lambda_functions :
            [
              "AWS/Lambda",
              "Invocations",
              "FunctionName",
              name,
              { label = key }
            ]
          ]
        }
      },

      # ======================================================
      # 11. Lambda - Errors
      # ======================================================
      {
        type   = "metric"
        x      = 12
        y      = 30
        width  = 12
        height = 6

        properties = {
          title  = "Lambda - Execution Errors"
          region = var.aws_region
          view   = "timeSeries"
          period = 300
          stat   = "Sum"

          metrics = [
            for key, name in local.lambda_functions :
            [
              "AWS/Lambda",
              "Errors",
              "FunctionName",
              name,
              { label = key }
            ]
          ]
        }
      },

      # ======================================================
      # 12. Lambda - Throttles
      # ======================================================
      {
        type   = "metric"
        x      = 0
        y      = 36
        width  = 12
        height = 6

        properties = {
          title  = "Lambda - Throttled Invocations"
          region = var.aws_region
          view   = "timeSeries"
          period = 300
          stat   = "Sum"

          metrics = [
            for key, name in local.lambda_functions :
            [
              "AWS/Lambda",
              "Throttles",
              "FunctionName",
              name,
              { label = key }
            ]
          ]
        }
      },

      # ======================================================
      # 13. Lambda - Duration p95
      # ======================================================
      {
        type   = "metric"
        x      = 12
        y      = 36
        width  = 12
        height = 6

        properties = {
          title  = "Lambda - Duration p95 (ms)"
          region = var.aws_region
          view   = "timeSeries"
          period = 300
          stat   = "p95"

          metrics = [
            for key, name in local.lambda_functions :
            [
              "AWS/Lambda",
              "Duration",
              "FunctionName",
              name,
              { label = key }
            ]
          ]
        }
      },

      # ======================================================
      # 14. Aurora Serverless v2 - ACU Utilization
      # ======================================================
      {
        type   = "metric"
        x      = 0
        y      = 42
        width  = 12
        height = 6

        properties = {
          title  = "Aurora Serverless v2 - ACU Utilization (%)"
          region = var.aws_region
          view   = "timeSeries"
          period = 300
          stat   = "Average"

          metrics = [
            [
              "AWS/RDS",
              "ACUUtilization",
              "DBInstanceIdentifier",
              var.aurora_instance_id,
              { label = "ACU Utilization (%)" }
            ]
          ]
        }
      },

      # ======================================================
      # 15. Aurora - Database Connections
      # ======================================================
      {
        type   = "metric"
        x      = 12
        y      = 42
        width  = 12
        height = 6

        properties = {
          title  = "Aurora - Database Connections"
          region = var.aws_region
          view   = "timeSeries"
          period = 300
          stat   = "Average"

          metrics = [
            [
              "AWS/RDS",
              "DatabaseConnections",
              "DBInstanceIdentifier",
              var.aurora_instance_id,
              { label = "Connections" }
            ]
          ]
        }
      },

      # ======================================================
      # 16. GuardDuty - Completed Malware Scans
      # ======================================================
      {
        type   = "metric"
        x      = 0
        y      = 48
        width  = 12
        height = 6

        properties = {
          title  = "GuardDuty - Completed Malware Scans"
          region = var.aws_region
          view   = "timeSeries"
          period = 300
          stat   = "Sum"

          metrics = [
            [
              "AWS/GuardDuty/MalwareProtection",
              "CompletedScanCount",
              "Malware Protection Plan Id",
              var.guardduty_plan_id,
              "Resource Name",
              data.terraform_remote_state.infra.outputs.document_bucket_id,
              { label = "Completed Scans" }
            ]
          ]
        }
      },

      # ======================================================
      # 17. GuardDuty - Malware Scan Incidents
      # ======================================================
      {
        type   = "metric"
        x      = 12
        y      = 48
        width  = 12
        height = 6

        properties = {
          title  = "GuardDuty - Malware Scan Incidents"
          region = var.aws_region
          view   = "timeSeries"
          period = 300
          stat   = "Sum"

          metrics = [
            [
              "AWS/GuardDuty/MalwareProtection",
              "InfectedScanCount",
              "Malware Protection Plan Id",
              var.guardduty_plan_id,
              "Resource Name",
              data.terraform_remote_state.infra.outputs.document_bucket_id,
              { label = "Infected" }
            ],
            [
              "AWS/GuardDuty/MalwareProtection",
              "FailedScanCount",
              "Malware Protection Plan Id",
              var.guardduty_plan_id,
              "Resource Name",
              data.terraform_remote_state.infra.outputs.document_bucket_id,
              { label = "Failed" }
            ],
            [
              "AWS/GuardDuty/MalwareProtection",
              "SkippedScanCount",
              "Malware Protection Plan Id",
              var.guardduty_plan_id,
              "Resource Name",
              data.terraform_remote_state.infra.outputs.document_bucket_id,
              "Skipped Reason",
              "Unsupported",
              { label = "Skipped - Unsupported" }
            ],
            [
              "AWS/GuardDuty/MalwareProtection",
              "SkippedScanCount",
              "Malware Protection Plan Id",
              var.guardduty_plan_id,
              "Resource Name",
              data.terraform_remote_state.infra.outputs.document_bucket_id,
              "Skipped Reason",
              "MissingPermissions",
              { label = "Skipped - Permissions" }
            ]
          ]
        }
      }
    ]
  })
}
