#!/bin/bash
set -e

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
TERRAFORM_DIR="$(dirname "$SCRIPT_DIR")"

RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

cd "$TERRAFORM_DIR"

echo -e "${RED}WARNING: This will destroy ALL resources!${NC}"
echo "This includes DynamoDB data, Cognito users, Lambda functions, S3 bucket, CloudFront, Bedrock Agent, KMS keys, IAM roles, and logs."
echo ""
read -p "Are you sure? Type 'yes' to confirm: " confirm
[ "$confirm" != "yes" ] && exit 0

echo ""
read -p "Type 'DESTROY' to proceed: " final_confirm
[ "$final_confirm" != "DESTROY" ] && exit 0

terraform destroy

echo -e "${YELLOW}Note: KMS keys have a 7-day deletion window${NC}"

