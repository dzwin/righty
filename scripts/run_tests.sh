#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TMP_BIN="$(mktemp -t righty-tests)"
trap 'rm -f "$TMP_BIN"' EXIT

echo "Compiling RightyCoreTests..."
swiftc -parse-as-library \
  -framework AppKit \
  -framework CryptoKit \
  -framework Foundation \
  -framework ImageIO \
  -framework UniformTypeIdentifiers \
  "$ROOT_DIR"/Shared/*.swift \
  "$ROOT_DIR/Righty/Services/GarbledNameFixer.swift" \
  "$ROOT_DIR/Tests/RightyCoreTests.swift" \
  -o "$TMP_BIN"

"$TMP_BIN"
