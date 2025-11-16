output "api_url" {
  description = "HTTP API Gateway endpoint URL"
  value       = aws_api_gateway_stage.prod.invoke_url
}

output "website_url" {
  description = "Frontend website URL"
  value       = "https://${aws_cloudfront_distribution.ui.domain_name}"
}

output "api_proxy_path" {
  description = "API proxy path through CloudFront"
  value       = "https://${aws_cloudfront_distribution.ui.domain_name}/api"
}

output "cloudfront_domain" {
  description = "CloudFront distribution domain name"
  value       = aws_cloudfront_distribution.ui.domain_name
}

output "cognito_user_pool_id" {
  description = "Cognito User Pool ID"
  value       = aws_cognito_user_pool.main.id
}

output "cognito_user_pool_client_id" {
  description = "Cognito User Pool Client ID"
  value       = aws_cognito_user_pool_client.main.id
}

output "bedrock_agent_id" {
  description = "Bedrock Agent ID"
  value       = aws_bedrockagent_agent.smart_todo.agent_id
}

output "bedrock_agent_alias_id" {
  description = "Bedrock Agent Alias ID"
  value       = aws_bedrockagent_agent_alias.smart_todo.agent_alias_id
}

output "token_encryption_key_id" {
  description = "KMS Key ID for token encryption"
  value       = aws_kms_key.token_encryption.key_id
}

output "token_encryption_key_arn" {
  description = "KMS Key ARN for token encryption"
  value       = aws_kms_key.token_encryption.arn
}

output "dynamodb_table_name" {
  description = "DynamoDB table name"
  value       = aws_dynamodb_table.main.name
}

output "s3_bucket_name" {
  description = "S3 bucket name for UI hosting"
  value       = aws_s3_bucket.ui.bucket
}

output "express_layer_arn" {
  description = "ARN of the Express.js Lambda layer"
  value       = aws_lambda_layer_version.express.arn
}

output "proxy_lambda_env_update_trigger" {
  description = "Trigger ID for proxy Lambda environment update (null_resource)"
  value       = null_resource.update_proxy_lambda_env.id
}

