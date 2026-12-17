#!/bin/sh
# Build the Linux test binary from the same Core sources the phone build uses. Usage: tools/build-linux.sh [out]
set -e
cd "$(dirname "$0")/.."
H=${SWIFT_HOST:-/home/claude/ios/tc/linux/host}
mkdir -p build
"$H/bin/swiftc" -O Core/*.swift Linux/*.swift Linux/equiv/*.swift -o "${1:-build/core_test}"
