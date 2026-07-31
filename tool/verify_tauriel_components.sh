#!/usr/bin/env sh
set -eu

cd "$(dirname "$0")/.."

dart test packages/tauriel_components
dart test -p chrome packages/tauriel_components/test/browser_runtime_test.dart
