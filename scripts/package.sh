#!/bin/bash
# Builds Vitra in Release and produces dist/Vitra.zip (ad-hoc signed, not notarized).
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -project Vitra/Vitra.xcodeproj -scheme Vitra -configuration Release \
  -derivedDataPath build/dd build CODE_SIGN_IDENTITY="-" ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO >/dev/null
mkdir -p dist
rm -f dist/Vitra.zip
ditto -c -k --keepParent build/dd/Build/Products/Release/Vitra.app dist/Vitra.zip
echo "OK → dist/Vitra.zip"
