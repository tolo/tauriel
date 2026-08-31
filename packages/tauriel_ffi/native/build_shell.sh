#!/bin/sh
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
source_file="$script_dir/tauriel_shell.m"

build_arch() {
  arch=$1
  case "$arch" in
    arm64) output_dir="$script_dir/macos-arm64" ;;
    x86_64) output_dir="$script_dir/macos-x64" ;;
    *) echo "Unsupported architecture: $arch" >&2; exit 2 ;;
  esac

  dylib="$output_dir/libwebview.dylib"
  shell="$output_dir/tauriel_shell"
  if [ ! -f "$dylib" ]; then
    echo "Missing $dylib; build the webview dylib first." >&2
    exit 1
  fi

  xcrun clang -arch "$arch" -mmacosx-version-min=10.13 -fobjc-arc -Wall -Wextra -Werror \
    -framework AppKit -o "$shell" "$source_file"
  codesign --force --sign - --timestamp=none "$shell"
  actual_archs=$(lipo -archs "$shell")
  if [ "$actual_archs" != "$arch" ]; then
    echo "Expected $arch shell, got: $actual_archs" >&2
    exit 1
  fi
  codesign --verify --strict "$shell"
  echo "Built and signed $shell"
}

case "${1:-all}" in
  all) build_arch arm64; build_arch x86_64 ;;
  arm64|x86_64) build_arch "$1" ;;
  *) echo "usage: $0 [all|arm64|x86_64]" >&2; exit 2 ;;
esac
