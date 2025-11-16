#!/bin/bash
set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

if [ -z "$1" ]; then
    BUCKET_NAME=$(terraform output -raw s3_bucket_name 2>/dev/null || echo "")
    [ -z "$BUCKET_NAME" ] && { echo -e "${RED}Usage: $0 <bucket-name>${NC}"; exit 1; }
else
    BUCKET_NAME=$1
fi

echo "Target bucket: $BUCKET_NAME"

aws s3api head-bucket --bucket "$BUCKET_NAME" 2>/dev/null || { echo -e "${RED}Bucket not found${NC}"; exit 1; }

OBJECT_COUNT=$(aws s3 ls "s3://${BUCKET_NAME}" --recursive | wc -l | tr -d ' ')
echo "Objects: $OBJECT_COUNT"
[ "$OBJECT_COUNT" -eq 0 ] && { echo -e "${GREEN}Already empty${NC}"; exit 0; }

echo -e "${YELLOW}This will delete all objects and versions${NC}"
read -p "Continue? (yes/no): " -r
[[ ! $REPLY =~ ^[Yy][Ee][Ss]$ ]] && exit 0

echo "Deleting versions..."
aws s3api list-object-versions --bucket "$BUCKET_NAME" --output json | \
    jq -r '.Versions[]? | "--key \"\(.Key)\" --version-id \"\(.VersionId)\""' | \
    xargs -I {} -P 10 aws s3api delete-object --bucket "$BUCKET_NAME" {} 2>/dev/null || true

echo "Deleting markers..."
aws s3api list-object-versions --bucket "$BUCKET_NAME" --output json | \
    jq -r '.DeleteMarkers[]? | "--key \"\(.Key)\" --version-id \"\(.VersionId)\""' | \
    xargs -I {} -P 10 aws s3api delete-object --bucket "$BUCKET_NAME" {} 2>/dev/null || true

aws s3 rm "s3://${BUCKET_NAME}" --recursive 2>/dev/null || true

REMAINING=$(aws s3 ls "s3://${BUCKET_NAME}" --recursive | wc -l | tr -d ' ')
[ "$REMAINING" -eq 0 ] && echo -e "${GREEN}✓ Bucket emptied${NC}" || echo -e "${YELLOW}Warning: $REMAINING objects remain${NC}"

