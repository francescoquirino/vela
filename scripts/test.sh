#!/bin/zsh
# Compiles and runs the streaming-parser tests (no Xcode or XCTest needed).
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p build/tests
cp scripts/test-sse.swift build/tests/main.swift
swiftc Sources/Vela/AI/SSEParser.swift build/tests/main.swift -o build/tests/run
build/tests/run
