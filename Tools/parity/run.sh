#!/bin/sh
# Runs the Android app's own tests against the Swift code. Needs Node 23.5 or later and Swift.
# lib/blocker, lib/take and lib/handoff hold screens' plumbing: their tests are ported to Swift instead.
set -e
cd "$(dirname "$0")/../.."
swift build --package-path HaggleKit --product ParityBridge
HAGGLE_BRIDGE="$(swift build --package-path HaggleKit --show-bin-path)/ParityBridge"
export HAGGLE_BRIDGE
cd ../lib
exec node --no-warnings --import ../ios/Tools/parity/hooks.mjs --test --test-timeout=60000 \
  avatar.test.ts danger.test.ts db.test.ts deals.test.ts duration.test.ts focus.test.ts scale.test.ts \
  sol.test.ts ../components/time.test.ts
