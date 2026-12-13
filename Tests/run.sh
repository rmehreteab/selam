#!/bin/sh
# Compiles the Foundation-only core of the app and runs the tests.
set -e
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -O -target arm64-apple-macos14.0 Selam/Core/*.swift Selam/AI/*.swift Tests/main.swift -o .build/core-tests
.build/core-tests "$(pwd)"
