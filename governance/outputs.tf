output "developers_group_name" {
  value = aws_iam_group.developers.name
}

output "developer_user_arns" {
  value = { for name, user in aws_iam_user.developers : name => user.arn }
}

output "github_actions_web_deploy_sbx_role_arn" {
  description = "Set as the AWS_ROLE_ARN variable on DocLens.Web.Template's GitHub \"sbx\" environment."
  value       = aws_iam_role.github_actions_web_deploy_sbx.arn
}

output "github_actions_lambda_deploy_sbx_role_arn" {
  description = "Set as the AWS_ROLE_ARN variable on DocLens.Lambda.Template's GitHub \"sbx\" environment."
  value       = aws_iam_role.github_actions_lambda_deploy_sbx.arn
}
