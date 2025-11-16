# ===================================
# Data Sources
# ===================================

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# ===================================
# DynamoDB Table
# ===================================

resource "aws_dynamodb_table" "main" {
  name         = var.dynamodb_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "PK"
  range_key    = "SK"

  attribute {
    name = "PK"
    type = "S"
  }

  attribute {
    name = "SK"
    type = "S"
  }

  ttl {
    attribute_name = "expiresAt"
    enabled        = true
  }

  point_in_time_recovery {
    enabled = true
  }

  tags = {
    Name = var.dynamodb_table_name
  }
}

# ===================================
# KMS Key for Token Encryption
# ===================================

resource "aws_kms_key" "token_encryption" {
  description             = "KMS key for encrypting/decrypting user tokens in Smart Todo App"
  deletion_window_in_days = 7
  enable_key_rotation     = true

  tags = {
    Name = "smart-todo-token-encryption"
  }
}

resource "aws_kms_alias" "token_encryption" {
  name          = "alias/smart-todo-token-encryption"
  target_key_id = aws_kms_key.token_encryption.key_id
}

# ===================================
# Cognito User Pool
# ===================================

resource "aws_cognito_user_pool" "main" {
  name = "${var.app_name}-UserPool"

  auto_verified_attributes = ["email"]

  username_attributes = ["email"]
  username_configuration {
    case_sensitive = false
  }

  schema {
    name                = "email"
    attribute_data_type = "String"
    required            = true
    mutable             = true

    string_attribute_constraints {
      min_length = 1
      max_length = 256
    }
  }

  password_policy {
    minimum_length                   = 8
    require_lowercase                = true
    require_uppercase                = true
    require_numbers                  = true
    require_symbols                  = true
    temporary_password_validity_days = 3
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }

  tags = {
    Name = "${var.app_name}-UserPool"
  }
}

# Cognito User Pool Client
resource "aws_cognito_user_pool_client" "main" {
  name         = "${var.app_name}-WebClient"
  user_pool_id = aws_cognito_user_pool.main.id

  generate_secret                      = false
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["implicit"]
  allowed_oauth_scopes                 = ["email", "openid", "profile"]
  callback_urls                        = var.cognito_callback_urls
  logout_urls                          = var.cognito_logout_urls
  supported_identity_providers         = ["COGNITO"]

  explicit_auth_flows = [
    "ALLOW_USER_PASSWORD_AUTH",
    "ALLOW_USER_SRP_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH"
  ]

  prevent_user_existence_errors = "ENABLED"
}

# ===================================
# Lambda Layer for Express.js
# ===================================

data "archive_file" "express_layer" {
  type        = "zip"
  source_dir  = "${path.module}/../shared/lambda-layers/express-layer"
  output_path = "${path.module}/builds/express-layer.zip"
}

resource "aws_lambda_layer_version" "express" {
  filename            = data.archive_file.express_layer.output_path
  layer_name          = "smart-todo-express-layer"
  compatible_runtimes = ["nodejs22.x"]
  description         = "Express.js and other dependencies"
  source_code_hash    = data.archive_file.express_layer.output_base64sha256
}

# ===================================
# IAM Roles
# ===================================

# IAM Role for Express API Lambda
resource "aws_iam_role" "api_lambda" {
  name = "smart-todo-api-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name = "smart-todo-api-lambda-role"
  }
}

# Policy for API Lambda
resource "aws_iam_role_policy" "api_lambda" {
  name = "smart-todo-api-lambda-policy"
  role = aws_iam_role.api_lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "dynamodb:GetItem",
          "dynamodb:PutItem",
          "dynamodb:UpdateItem",
          "dynamodb:DeleteItem",
          "dynamodb:Query",
          "dynamodb:Scan",
          "dynamodb:BatchWriteItem"
        ]
        Resource = aws_dynamodb_table.main.arn
      },
      {
        Effect = "Allow"
        Action = [
          "bedrock:InvokeAgent"
        ]
        Resource = [
          "arn:aws:bedrock:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:agent/*",
          "arn:aws:bedrock:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:agent-alias/*/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:DescribeKey"
        ]
        Resource = aws_kms_key.token_encryption.arn
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/smart-todo-api:*"
      }
    ]
  })
}

# IAM Role for Proxy Lambda
resource "aws_iam_role" "proxy_lambda" {
  name = "smart-todo-proxy-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name = "smart-todo-proxy-lambda-role"
  }
}

# Policy for Proxy Lambda
resource "aws_iam_role_policy" "proxy_lambda" {
  name = "smart-todo-proxy-lambda-policy"
  role = aws_iam_role.proxy_lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "dynamodb:GetItem",
          "dynamodb:PutItem",
          "dynamodb:UpdateItem",
          "dynamodb:DeleteItem",
          "dynamodb:Query",
          "dynamodb:Scan",
          "dynamodb:BatchWriteItem"
        ]
        Resource = aws_dynamodb_table.main.arn
      },
      {
        Effect = "Allow"
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:DescribeKey"
        ]
        Resource = aws_kms_key.token_encryption.arn
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/smart-todo-proxy:*"
      }
    ]
  })
}

# IAM Role for Bedrock Agent
resource "aws_iam_role" "bedrock_agent" {
  name = "smart-todo-bedrock-agent-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "bedrock.amazonaws.com"
        }
        Action = "sts:AssumeRole"
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
          ArnLike = {
            "aws:SourceArn" = "arn:aws:bedrock:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:agent/*"
          }
        }
      }
    ]
  })

  tags = {
    Name = "smart-todo-bedrock-agent-role"
  }
}

# Policy for Bedrock Agent
resource "aws_iam_role_policy" "bedrock_agent" {
  name = "smart-todo-bedrock-agent-policy"
  role = aws_iam_role.bedrock_agent.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "bedrock:InvokeModel"
        ]
        Resource = "arn:aws:bedrock:${data.aws_region.current.name}::foundation-model/${var.bedrock_foundation_model}"
      }
    ]
  })
}

# ===================================
# CloudWatch Log Groups
# ===================================

resource "aws_cloudwatch_log_group" "api_lambda" {
  name              = "/aws/lambda/smart-todo-api"
  retention_in_days = var.log_retention_days
}

resource "aws_cloudwatch_log_group" "proxy_lambda" {
  name              = "/aws/lambda/smart-todo-proxy"
  retention_in_days = var.log_retention_days
}

# ===================================
# Lambda Functions
# ===================================

# Build API Lambda
data "archive_file" "api_lambda" {
  type        = "zip"
  source_dir  = "${path.module}/../api"
  output_path = "${path.module}/builds/api-lambda.zip"
  excludes = [
    "node_modules",
    ".git",
    ".gitignore",
    "*.md",
    "tests"
  ]
}

# API Lambda Function
resource "aws_lambda_function" "api" {
  filename         = data.archive_file.api_lambda.output_path
  function_name    = "smart-todo-api"
  role             = aws_iam_role.api_lambda.arn
  handler          = "dist/app.handler"
  runtime          = "nodejs22.x"
  timeout          = var.lambda_timeout
  memory_size      = var.lambda_memory_size
  source_code_hash = data.archive_file.api_lambda.output_base64sha256

  layers = [aws_lambda_layer_version.express.arn]

  environment {
    variables = {
      TABLE_NAME             = aws_dynamodb_table.main.name
      NODE_ENV               = "production"
      USER_POOL_ID           = aws_cognito_user_pool.main.id
      BEDROCK_AGENT_ID       = aws_bedrockagent_agent.smart_todo.agent_id
      BEDROCK_AGENT_ALIAS_ID = aws_bedrockagent_agent_alias.smart_todo.agent_alias_id
      KMS_KEY_ID             = aws_kms_key.token_encryption.key_id
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.api_lambda,
    aws_iam_role_policy.api_lambda
  ]

  tags = {
    Name = "smart-todo-api"
  }
}

# Build Proxy Lambda
data "archive_file" "proxy_lambda" {
  type        = "zip"
  source_dir  = "${path.module}/../proxy"
  output_path = "${path.module}/builds/proxy-lambda.zip"
  excludes = [
    "node_modules",
    ".git",
    ".gitignore",
    "*.md"
  ]
}

# Proxy Lambda Function
resource "aws_lambda_function" "proxy" {
  filename         = data.archive_file.proxy_lambda.output_path
  function_name    = "smart-todo-proxy"
  role             = aws_iam_role.proxy_lambda.arn
  handler          = "dist/index.handler"
  runtime          = "nodejs22.x"
  timeout          = 60
  memory_size      = 256
  source_code_hash = data.archive_file.proxy_lambda.output_base64sha256

  layers = [aws_lambda_layer_version.express.arn]

  environment {
    variables = {
      USE_MOCK_RESPONSES = "false"
      API_HOST           = "placeholder-will-be-updated"
      API_BASE_PATH      = "/api"
      TABLE_NAME         = aws_dynamodb_table.main.name
      KMS_KEY_ID         = aws_kms_key.token_encryption.key_id
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.proxy_lambda,
    aws_iam_role_policy.proxy_lambda
  ]

  tags = {
    Name = "smart-todo-proxy"
  }

  lifecycle {
    ignore_changes = [environment]
  }
}

# Lambda Permission for Bedrock Agent to invoke Proxy Lambda
resource "aws_lambda_permission" "bedrock_invoke_proxy" {
  statement_id  = "AllowBedrockAgentInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.proxy.function_name
  principal     = "bedrock.amazonaws.com"
  source_arn    = "arn:aws:bedrock:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:agent/*"
}

# ===================================
# API Gateway REST API
# ===================================

resource "aws_api_gateway_rest_api" "main" {
  name        = "Smart Todo API"
  description = "API for Smart Todo application"

  endpoint_configuration {
    types = ["REGIONAL"]
  }
}

# Cognito Authorizer
resource "aws_api_gateway_authorizer" "cognito" {
  name            = "SmartTodoApiAuthorizer"
  rest_api_id     = aws_api_gateway_rest_api.main.id
  type            = "COGNITO_USER_POOLS"
  provider_arns   = [aws_cognito_user_pool.main.arn]
  identity_source = "method.request.header.Authorization"
}

# Lambda Integration
resource "aws_api_gateway_integration" "lambda_root" {
  rest_api_id             = aws_api_gateway_rest_api.main.id
  resource_id             = aws_api_gateway_rest_api.main.root_resource_id
  http_method             = aws_api_gateway_method.root.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.api.invoke_arn
}

# Root Resource Method
resource "aws_api_gateway_method" "root" {
  rest_api_id   = aws_api_gateway_rest_api.main.id
  resource_id   = aws_api_gateway_rest_api.main.root_resource_id
  http_method   = "ANY"
  authorization = "COGNITO_USER_POOLS"
  authorizer_id = aws_api_gateway_authorizer.cognito.id
}

# Proxy Resource
resource "aws_api_gateway_resource" "proxy" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_rest_api.main.root_resource_id
  path_part   = "{proxy+}"
}

# Proxy Resource Method
resource "aws_api_gateway_method" "proxy" {
  rest_api_id   = aws_api_gateway_rest_api.main.id
  resource_id   = aws_api_gateway_resource.proxy.id
  http_method   = "ANY"
  authorization = "COGNITO_USER_POOLS"
  authorizer_id = aws_api_gateway_authorizer.cognito.id

  request_parameters = {
    "method.request.path.proxy" = true
  }
}

# Proxy Integration
resource "aws_api_gateway_integration" "lambda_proxy" {
  rest_api_id             = aws_api_gateway_rest_api.main.id
  resource_id             = aws_api_gateway_resource.proxy.id
  http_method             = aws_api_gateway_method.proxy.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.api.invoke_arn

  request_parameters = {
    "integration.request.path.proxy" = "method.request.path.proxy"
  }
}

# API Resource for CloudFront Integration
resource "aws_api_gateway_resource" "api" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_rest_api.main.root_resource_id
  path_part   = "api"
}

# API Proxy Resource
resource "aws_api_gateway_resource" "api_proxy" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_resource.api.id
  path_part   = "{proxy+}"
}

# API Proxy Method
resource "aws_api_gateway_method" "api_proxy" {
  rest_api_id   = aws_api_gateway_rest_api.main.id
  resource_id   = aws_api_gateway_resource.api_proxy.id
  http_method   = "ANY"
  authorization = "COGNITO_USER_POOLS"
  authorizer_id = aws_api_gateway_authorizer.cognito.id

  request_parameters = {
    "method.request.path.proxy" = true
  }
}

# API Proxy Integration
resource "aws_api_gateway_integration" "lambda_api_proxy" {
  rest_api_id             = aws_api_gateway_rest_api.main.id
  resource_id             = aws_api_gateway_resource.api_proxy.id
  http_method             = aws_api_gateway_method.api_proxy.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.api.invoke_arn

  request_parameters = {
    "integration.request.path.proxy" = "method.request.path.proxy"
  }
}

# API Gateway Deployment
resource "aws_api_gateway_deployment" "main" {
  rest_api_id = aws_api_gateway_rest_api.main.id

  depends_on = [
    aws_api_gateway_integration.lambda_root,
    aws_api_gateway_integration.lambda_proxy,
    aws_api_gateway_integration.lambda_api_proxy
  ]

  lifecycle {
    create_before_destroy = true
  }
}

# API Gateway Stage
resource "aws_api_gateway_stage" "prod" {
  deployment_id = aws_api_gateway_deployment.main.id
  rest_api_id   = aws_api_gateway_rest_api.main.id
  stage_name    = "prod"
}

# Lambda Permission for API Gateway
resource "aws_lambda_permission" "api_gateway" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.main.execution_arn}/*/*"
}

# CORS Configuration
resource "aws_api_gateway_gateway_response" "cors_4xx" {
  rest_api_id   = aws_api_gateway_rest_api.main.id
  response_type = "DEFAULT_4XX"

  response_parameters = {
    "gatewayresponse.header.Access-Control-Allow-Origin"  = "'*'"
    "gatewayresponse.header.Access-Control-Allow-Headers" = "'Content-Type,Authorization,X-Amz-Date,X-Api-Key,X-Amz-Security-Token'"
    "gatewayresponse.header.Access-Control-Allow-Methods" = "'GET,POST,PUT,DELETE,OPTIONS'"
  }
}

resource "aws_api_gateway_gateway_response" "cors_5xx" {
  rest_api_id   = aws_api_gateway_rest_api.main.id
  response_type = "DEFAULT_5XX"

  response_parameters = {
    "gatewayresponse.header.Access-Control-Allow-Origin"  = "'*'"
    "gatewayresponse.header.Access-Control-Allow-Headers" = "'Content-Type,Authorization,X-Amz-Date,X-Api-Key,X-Amz-Security-Token'"
    "gatewayresponse.header.Access-Control-Allow-Methods" = "'GET,POST,PUT,DELETE,OPTIONS'"
  }
}

# ===================================
# S3 Bucket for UI Hosting
# ===================================

resource "aws_s3_bucket" "ui" {
  bucket_prefix = "smart-todo-ui-"
  force_destroy = true

  tags = {
    Name = "smart-todo-ui"
  }
}

resource "aws_s3_bucket_public_access_block" "ui" {
  bucket = aws_s3_bucket.ui.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "ui" {
  bucket = aws_s3_bucket.ui.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "ui" {
  bucket = aws_s3_bucket.ui.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# S3 Bucket Policy for CloudFront
resource "aws_s3_bucket_policy" "ui" {
  bucket = aws_s3_bucket.ui.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowCloudFrontServicePrincipal"
        Effect = "Allow"
        Principal = {
          Service = "cloudfront.amazonaws.com"
        }
        Action   = "s3:GetObject"
        Resource = "${aws_s3_bucket.ui.arn}/*"
        Condition = {
          StringEquals = {
            "AWS:SourceArn" = aws_cloudfront_distribution.ui.arn
          }
        }
      }
    ]
  })
}

# ===================================
# CloudFront Distribution
# ===================================

resource "aws_cloudfront_origin_access_control" "ui" {
  name                              = "smart-todo-ui-oac"
  description                       = "OAC for Smart Todo UI"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "ui" {
  enabled             = true
  is_ipv6_enabled     = true
  default_root_object = "index.html"
  http_version        = "http2"
  price_class         = "PriceClass_100"

  # S3 Origin
  origin {
    domain_name              = aws_s3_bucket.ui.bucket_regional_domain_name
    origin_id                = "S3-${aws_s3_bucket.ui.id}"
    origin_access_control_id = aws_cloudfront_origin_access_control.ui.id
  }

  # API Gateway Origin
  origin {
    domain_name = replace(replace(aws_api_gateway_stage.prod.invoke_url, "https://", ""), "/prod", "")
    origin_id   = "API-Gateway"
    origin_path = "/prod"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  # Default behavior for S3
  default_cache_behavior {
    allowed_methods  = ["GET", "HEAD", "OPTIONS"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = "S3-${aws_s3_bucket.ui.id}"

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }

    viewer_protocol_policy = "redirect-to-https"
    min_ttl                = 0
    default_ttl            = 3600
    max_ttl                = 86400
    compress               = true
  }

  # Behavior for /api/* paths
  ordered_cache_behavior {
    path_pattern     = "/api/*"
    allowed_methods  = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = "API-Gateway"

    forwarded_values {
      query_string = true
      headers      = ["Authorization", "Content-Type", "X-Api-Key"]

      cookies {
        forward = "all"
      }
    }

    viewer_protocol_policy = "redirect-to-https"
    min_ttl                = 0
    default_ttl            = 0
    max_ttl                = 0
    compress               = true
  }

  # Error responses for SPA
  custom_error_response {
    error_code         = 404
    response_code      = 200
    response_page_path = "/index.html"
  }

  custom_error_response {
    error_code         = 403
    response_code      = 200
    response_page_path = "/index.html"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
    minimum_protocol_version       = "TLSv1.2_2021"
    ssl_support_method             = "sni-only"
  }

  tags = {
    Name = "smart-todo-ui"
  }
}

# ===================================
# Update Proxy Lambda Environment (Post-CloudFront)
# ===================================

# This null_resource updates the proxy Lambda's API_HOST environment variable
# after CloudFront is created to break the circular dependency
resource "null_resource" "update_proxy_lambda_env" {
  triggers = {
    cloudfront_domain = aws_cloudfront_distribution.ui.domain_name
    lambda_arn        = aws_lambda_function.proxy.arn
  }

  provisioner "local-exec" {
    command = <<-EOT
      aws lambda update-function-configuration \
        --function-name ${aws_lambda_function.proxy.function_name} \
        --environment "Variables={USE_MOCK_RESPONSES=false,API_HOST=${aws_cloudfront_distribution.ui.domain_name},API_BASE_PATH=/api,TABLE_NAME=${aws_dynamodb_table.main.name},KMS_KEY_ID=${aws_kms_key.token_encryption.key_id}}" \
        --region ${data.aws_region.current.name}
    EOT
  }

  depends_on = [
    aws_cloudfront_distribution.ui,
    aws_lambda_function.proxy
  ]
}

# ===================================
# Bedrock Agent
# ===================================

resource "aws_bedrockagent_agent" "smart_todo" {
  agent_name                  = "SmartTodoAgent-${formatdate("YYYYMMDDhhmmss", timestamp())}"
  agent_resource_role_arn     = aws_iam_role.bedrock_agent.arn
  foundation_model            = var.bedrock_foundation_model
  idle_session_ttl_in_seconds = 1800
  description                 = "Smart Todo Agent using OpenAPI schema"

  instruction = file("${path.module}/agent-prompt.txt")

  memory_configuration {
    enabled_memory_types = ["SESSION_SUMMARY"]
    storage_days         = 30
  }

  tags = {
    Name = "SmartTodoAgent"
  }
}

# Bedrock Agent Action Group
resource "aws_bedrockagent_agent_action_group" "todo_operations" {
  agent_id                   = aws_bedrockagent_agent.smart_todo.agent_id
  agent_version              = "DRAFT"
  action_group_name          = "TodoOperations"
  description                = "Action group for managing todo items and their notes"
  skip_resource_in_use_check = true

  action_group_executor {
    lambda = aws_lambda_function.proxy.arn
  }

  api_schema {
    payload = file("${path.module}/../proxy/src/todo-api-schema.json")
  }

  depends_on = [
    aws_lambda_permission.bedrock_invoke_proxy
  ]
}

# Prepare the agent
resource "aws_bedrockagent_agent_alias" "smart_todo" {
  agent_id         = aws_bedrockagent_agent.smart_todo.agent_id
  agent_alias_name = "prod-${formatdate("YYYYMMDDhhmm", timestamp())}"
  description      = "Production alias for the Smart Todo Agent"

  depends_on = [
    aws_bedrockagent_agent_action_group.todo_operations
  ]

  lifecycle {
    create_before_destroy = true
  }
}

