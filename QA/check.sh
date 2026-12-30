#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
mkdir -p .build/qa10
sources=()
for f in Sources/*.swift; do
  if [[ "$f" != Sources/main.swift ]]; then sources+=("$f"); fi
done
swiftc -swift-version 5 -target "$(uname -m)-apple-macos13" -whole-module-optimization -Onone "${sources[@]}" QA/main.swift -o .build/qa10/render
.build/qa10/render
