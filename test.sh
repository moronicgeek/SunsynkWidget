#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build
swiftc -module-cache-path "$PWD/.build/modules" Core/*.swift Tests/Check.swift -o .build/check
.build/check "$@"
