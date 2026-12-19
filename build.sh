#!/usr/bin/env bash
# 一键构建 MacPulse 并输出 dist/MacPulse.app
set -euo pipefail

cd "$(dirname "$0")"

if command -v xcodegen >/dev/null 2>&1; then
  xcodegen generate >/dev/null
fi

xcodebuild \
  -project MacPulse.xcodeproj \
  -scheme MacPulse \
  -configuration Release \
  -derivedDataPath build/dd \
  -destination 'platform=macOS' \
  build > build/xcodebuild.log 2>&1 || {
    grep -E 'error:|\*\* BUILD FAILED' build/xcodebuild.log | head -40
    exit 1
  }

grep -E '\*\* BUILD SUCCEEDED' build/xcodebuild.log

APP_SRC="build/dd/Build/Products/Release/MacPulse.app"
rm -rf dist/MacPulse.app
ditto "$APP_SRC" dist/MacPulse.app

codesign --force --deep --sign - dist/MacPulse.app >/dev/null 2>&1 || true
codesign --verify --deep --strict dist/MacPulse.app && echo "签名校验通过"

echo "已输出: $(pwd)/dist/MacPulse.app"
