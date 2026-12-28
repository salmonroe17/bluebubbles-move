#!/bin/zsh
# Runs the checks on made-up Macs in a temporary folder.
set -e
cd "${0:h}"
mkdir -p build
swiftc -swift-version 5 Sources/Core/*.swift Tests/main.swift -o build/tests
./build/tests
