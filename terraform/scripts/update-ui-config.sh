#!/bin/bash
set -e

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
TERRAFORM_DIR="$(dirname "$SCRIPT_DIR")"
PROJECT_ROOT="$(dirname "$TERRAFORM_DIR")"

GREEN='\033[0;32m'
NC='\033[0m'

cd "$TERRAFORM_DIR"

USER_POOL_ID=$(terraform output -raw cognito_user_pool_id 2>/dev/null)
USER_POOL_CLIENT_ID=$(terraform output -raw cognito_user_pool_client_id 2>/dev/null)
CLOUDFRONT_DOMAIN=$(terraform output -raw cloudfront_domain 2>/dev/null)
AWS_REGION=$(terraform output -json 2>/dev/null | jq -r '.aws_region.value // "eu-central-1"')

[ -z "$AWS_REGION" ] || [ "$AWS_REGION" == "null" ] && AWS_REGION="eu-central-1"
[ -z "$USER_POOL_ID" ] || [ -z "$USER_POOL_CLIENT_ID" ] && { echo "Error: Missing Cognito config"; exit 1; }

cat > "$PROJECT_ROOT/ui/public/config.js" << EOF
window.APP_CONFIG = {
  cognito: {
    userPoolId: '${USER_POOL_ID}',
    userPoolClientId: '${USER_POOL_CLIENT_ID}',
    region: '${AWS_REGION}'
  },
  api: {
    endpoint: 'https://${CLOUDFRONT_DOMAIN}/api'
  }
};
EOF

cat > "$PROJECT_ROOT/ui/.env.production" << EOF
VITE_COGNITO_USER_POOL_ID=${USER_POOL_ID}
VITE_COGNITO_USER_POOL_CLIENT_ID=${USER_POOL_CLIENT_ID}
VITE_COGNITO_REGION=${AWS_REGION}
VITE_API_ENDPOINT=https://${CLOUDFRONT_DOMAIN}/api
VITE_CLOUDFRONT_DOMAIN=${CLOUDFRONT_DOMAIN}
EOF

cat > "$PROJECT_ROOT/ui/.env.local" << EOF
VITE_COGNITO_USER_POOL_ID=${USER_POOL_ID}
VITE_COGNITO_USER_POOL_CLIENT_ID=${USER_POOL_CLIENT_ID}
VITE_COGNITO_REGION=${AWS_REGION}
VITE_API_ENDPOINT=https://${CLOUDFRONT_DOMAIN}/api
VITE_CLOUDFRONT_DOMAIN=${CLOUDFRONT_DOMAIN}
EOF

cd "$PROJECT_ROOT/ui"
npm install
npm run build

echo -e "${GREEN}✓ UI rebuilt. Next: ./scripts/upload-ui.sh${NC}"

