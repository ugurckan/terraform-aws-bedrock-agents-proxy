#!/bin/bash
set -e

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
TERRAFORM_DIR="$(dirname "$SCRIPT_DIR")"
PROJECT_ROOT="$(dirname "$TERRAFORM_DIR")"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

cd "$TERRAFORM_DIR"

USER_POOL_ID=$(terraform output -raw cognito_user_pool_id 2>/dev/null)
USER_POOL_CLIENT_ID=$(terraform output -raw cognito_user_pool_client_id 2>/dev/null)
CLOUDFRONT_DOMAIN=$(terraform output -raw cloudfront_domain 2>/dev/null)
AWS_REGION=$(terraform output -json | jq -r '.aws_region.value // "eu-central-1"')

[ -z "$USER_POOL_ID" ] || [ -z "$USER_POOL_CLIENT_ID" ] && { echo "Error: Missing Cognito config"; exit 1; }

echo "User Pool ID: $USER_POOL_ID"
echo "Client ID: $USER_POOL_CLIENT_ID"
echo "CloudFront: $CLOUDFRONT_DOMAIN"
echo "Region: $AWS_REGION"

for f in "$PROJECT_ROOT/ui/src/config/amplify.ts" "$PROJECT_ROOT/ui/src/config/auth-config.ts" "$PROJECT_ROOT/ui/src/context/amplify-config.ts"; do
    if [ -f "$f" ]; then
        echo -e "${YELLOW}Update $f with:${NC}"
        echo "  userPoolId: '$USER_POOL_ID'"
        echo "  userPoolClientId: '$USER_POOL_CLIENT_ID'"
        echo "  region: '$AWS_REGION'"
        read -p "Updated? (yes/no): " updated
        [ "$updated" != "yes" ] && exit 0
        break
    fi
done

cd "$PROJECT_ROOT/ui"
npm run build

bash "$SCRIPT_DIR/upload-ui.sh"

echo "Update terraform.tfvars with:"
echo "cognito_callback_urls = [\"https://$CLOUDFRONT_DOMAIN\"]"
echo "cognito_logout_urls   = [\"https://$CLOUDFRONT_DOMAIN\"]"
read -p "Apply Terraform update? (yes/no): " apply_tf

if [ "$apply_tf" == "yes" ]; then
    cd "$TERRAFORM_DIR"
    if [ ! -f "terraform.tfvars" ]; then
        cat > terraform.tfvars << EOF
cognito_callback_urls = ["https://$CLOUDFRONT_DOMAIN"]
cognito_logout_urls   = ["https://$CLOUDFRONT_DOMAIN"]
EOF
    fi
    terraform apply -auto-approve
fi

echo -e "${GREEN}✓ Complete. Access: https://$CLOUDFRONT_DOMAIN${NC}"

