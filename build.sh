#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p build
work=$(mktemp -d build/buci.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
app="$work/补词.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
cp Resources/* src/buci.lua "$app/Contents/Resources/"
xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path "$PWD/build/modules" \
  src/main.swift -o "$app/Contents/MacOS/BuCi"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ -e build/补词.app ]]; then
  mv build/补词.app "$work/previous.app"
fi
mv "$app" build/
echo "已生成 build/补词.app"
