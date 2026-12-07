#!/bin/bash
# Builds ClaudePet.app (Apple silicon + Intel) and ClaudePet.zip. Needs Xcode Command Line Tools.
set -e
cd "$(dirname "$0")"
rm -rf build && mkdir -p build/ClaudePet.app/Contents/{MacOS,Resources}
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target $arch-apple-macos11 Sources/*.swift -o build/ClaudePet-$arch
done
lipo -create build/ClaudePet-arm64 build/ClaudePet-x86_64 -output build/ClaudePet.app/Contents/MacOS/ClaudePet
cp Info.plist build/ClaudePet.app/Contents/
cp LICENSE LICENSE-mascot.txt build/ClaudePet.app/Contents/Resources/
codesign -f -s - build/ClaudePet.app
(cd build && ditto -c -k --keepParent ClaudePet.app ClaudePet.zip)
echo "build/ClaudePet.zip"
