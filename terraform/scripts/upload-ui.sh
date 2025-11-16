#!/bin/bash
set -e

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
TERRAFORM_DIR="$(dirname "$SCRIPT_DIR")"
PROJECT_ROOT="$(dirname "$TERRAFORM_DIR")"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

cd "$TERRAFORM_DIR"

S3_BUCKET=$(terraform output -raw s3_bucket_name 2>/dev/null)
CLOUDFRONT_DOMAIN=$(terraform output -raw cloudfront_domain 2>/dev/null)
USER_POOL_ID=$(terraform output -raw cognito_user_pool_id 2>/dev/null)
USER_POOL_CLIENT_ID=$(terraform output -raw cognito_user_pool_client_id 2>/dev/null)
AWS_REGION=$(terraform output -json 2>/dev/null | jq -r '.aws_region.value // "eu-central-1"')

[ -z "$S3_BUCKET" ] && { echo "Error: S3 bucket not found"; exit 1; }
[ ! -d "$PROJECT_ROOT/ui/dist" ] && { echo "Error: UI not built"; exit 1; }

cat > "$PROJECT_ROOT/ui/dist/config.js" << EOF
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

echo "Uploading to S3..."
aws s3 sync "$PROJECT_ROOT/ui/dist" "s3://$S3_BUCKET/" --delete --cache-control "public, max-age=31536000"

echo "Invalidating CloudFront..."
DISTRIBUTION_ID=$(aws cloudfront list-distributions \
    --query "DistributionList.Items[?contains(Origins.Items[0].DomainName, '$S3_BUCKET')].Id | [0]" \
    --output text)

if [ -z "$DISTRIBUTION_ID" ] || [ "$DISTRIBUTION_ID" == "None" ]; then
    echo -e "${YELLOW}CloudFront distribution not found${NC}"
else
    INVALIDATION_ID=$(aws cloudfront create-invalidation \
        --distribution-id "$DISTRIBUTION_ID" \
        --paths "/*" \
        --query 'Invalidation.Id' \
        --output text)
    echo -e "${GREEN}✓ Invalidation: $INVALIDATION_ID (takes 5-10 min)${NC}"
fi

echo -e "${GREEN}✓ Complete. Access: https://$CLOUDFRONT_DOMAIN${NC}"

