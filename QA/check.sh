#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
mkdir -p .build/qa
sources=()
for f in Sources/*.swift; do
  if [[ "$f" != Sources/main.swift ]]; then sources+=("$f"); fi
done
swiftc -swift-version 5 -target "$(uname -m)-apple-macos13" -whole-module-optimization -Onone "${sources[@]}" QA/*.swift -o .build/qa/render
.build/qa/render
