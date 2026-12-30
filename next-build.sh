#!/bin/bash
set -eu
cd "$(dirname "$0")"
if [[ $# != 1 || -z "$1" ]]; then
  echo 'Использование: ./next-build.sh "Что изменилось"' >&2
  exit 1
fi
current=$(plutil -extract CFBundleVersion raw Info.plist)
next=$((current+1))
plutil -replace CFBundleVersion -string "$next" Info.plist
printf '\n- **%s**  %s\n' "$next" "$1" >> CHANGELOG.md
echo "Wing 0.1 · $next"
