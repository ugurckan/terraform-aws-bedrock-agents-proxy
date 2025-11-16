#!/bin/bash
set -e

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
TERRAFORM_DIR="$(dirname "$SCRIPT_DIR")"
PROJECT_ROOT="$(dirname "$TERRAFORM_DIR")"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo "Checking prerequisites..."
command -v aws &> /dev/null || { echo -e "${RED}AWS CLI required${NC}"; exit 1; }
command -v terraform &> /dev/null || { echo -e "${RED}Terraform required${NC}"; exit 1; }
command -v node &> /dev/null || { echo -e "${RED}Node.js required${NC}"; exit 1; }
aws sts get-caller-identity &> /dev/null || { echo -e "${RED}AWS credentials not configured${NC}"; exit 1; }

echo "Building components..."
bash "$SCRIPT_DIR/build-all.sh"

cd "$TERRAFORM_DIR"
[ ! -d ".terraform" ] && terraform init

mkdir -p builds

echo "Planning deployment..."
terraform plan -out=tfplan

echo -e "${YELLOW}Ready to deploy. Continue? (yes/no):${NC}"
read confirm
if [ "$confirm" != "yes" ]; then
    rm -f tfplan
    exit 0
fi

terraform apply tfplan
rm -f tfplan

terraform output -json > outputs.json
terraform output > outputs.txt

WEBSITE_URL=$(terraform output -raw website_url 2>/dev/null || echo "")
CLOUDFRONT_DOMAIN=$(terraform output -raw cloudfront_domain 2>/dev/null || echo "")

echo -e "${GREEN}✓ Deployment complete${NC}"
echo "Website: $WEBSITE_URL"
echo "CloudFront: $CLOUDFRONT_DOMAIN"
echo ""
echo "Run post-deployment update? (yes/no):"
read post_deploy
[ "$post_deploy" == "yes" ] && bash "$SCRIPT_DIR/post-deploy-update.sh"

