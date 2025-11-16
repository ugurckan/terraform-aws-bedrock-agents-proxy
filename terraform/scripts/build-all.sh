#!/bin/bash
set -e

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_ROOT="$(dirname "$(dirname "$SCRIPT_DIR")")"

echo "Building API Lambda..."
cd "$PROJECT_ROOT/api"
npm install
npm run build

echo "Building Proxy Lambda..."
cd "$PROJECT_ROOT/proxy"
npm install
npm run build

echo "Building Express Layer..."
cd "$PROJECT_ROOT/shared/lambda-layers/express-layer/nodejs"
npm install --production

echo "Building UI..."
cd "$PROJECT_ROOT/ui"
npm install
npm run build

echo "✓ Build complete"

