#!/bin/bash
set -eu
cd "$(dirname "$0")"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
mkdir -p .build dist
out=${WING_OUT:-dist}
app="$out/Wing.app/Contents"
mkdir -p "$app"/{MacOS,Resources}
cp Info.plist "$app/"
cp Assets/MenuWing.svg "$app/Resources/"
if [[ ! -f ".build/fit/Winter/Wing.icns" || Assets/Winter.png -nt .build/fit/Winter/Wing.icns || Assets/Night.png -nt .build/fit/Night/Wing.icns || ! -f ".build/fit/Day/Assets.car" || Wing.icon/icon.json -nt .build/fit/Day/Assets.car || Assets/Day.png -nt .build/fit/Day/Assets.car ]]; then
 bash icon.sh
fi
cp .build/fit/Day/{Assets.car,Wing.icns} "$app/Resources/"
cp .build/fit/Day/Wing.icns "$app/Resources/Day.icns"
for style in Night Winter;do
 cp ".build/fit/$style/Wing.icns" "$app/Resources/$style.icns"
done
for arch in x86_64 arm64; do
 swiftc -swift-version 5 -target "$arch-apple-macos13" -O -whole-module-optimization Sources/*.swift -o ".build/$arch"
done
lipo -create .build/x86_64 .build/arm64 -output "$app/MacOS/Wing"
codesign -f -s "${WING_SIGN_IDENTITY:--}" "$out/Wing.app"
codesign --verify --strict "$out/Wing.app"
"$app/MacOS/Wing" --test
ditto -c -k --keepParent "$out/Wing.app" "$out/Wing.zip"
