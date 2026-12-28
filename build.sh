#!/bin/zsh
# Builds build/BlueBubbles Move.app for Intel and Apple chips, and a zip to copy to both Macs.
# Needs only the Xcode command line tools. They no longer include the Intel compatibility library for
# Swift concurrency, which this app does not use, so it is left out below.
set -e
cd "${0:h}"
app="build/BlueBubbles Move.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
jobs_=()
for chip in x86_64 arm64; do
    swiftc -O -wmo -swift-version 5 -runtime-compatibility-version none -target $chip-apple-macos12.0 -parse-as-library Sources/Core/*.swift Sources/App/*.swift -o build/move-$chip &
    jobs_+=($!)
done
for j in $jobs_; do wait $j; done
lipo -create build/move-x86_64 build/move-arm64 -output "$app/MacOS/BlueBubblesMove"
cp Resources/Info.plist "$app/Info.plist"
cp Resources/AppIcon.icns Resources/*.ttf Resources/Phosphor-LICENSE.txt "$app/Resources/"
codesign --force --sign - "build/BlueBubbles Move.app"
rm -f build/BlueBubbles-Move.zip
ditto -c -k --norsrc --noextattr --keepParent "build/BlueBubbles Move.app" build/BlueBubbles-Move.zip
echo "Built build/BlueBubbles Move.app and build/BlueBubbles-Move.zip"
