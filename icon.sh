#!/bin/bash
set -eu
cd "$(dirname "$0")"
for style in Day Night Winter; do
 out="$PWD/.build/fit/$style"
 mkdir -p "$out/Wing.icon/Assets"
 cp Wing.icon/icon.json "$out/Wing.icon/"
 cp "Assets/$style.png" "$out/Wing.icon/Assets/Window.png"
 xcrun actool "$out/Wing.icon" --compile "$out" --app-icon Wing --output-partial-info-plist "$out/partial.plist" --platform macosx --minimum-deployment-target 13.0 --target-device mac
done
