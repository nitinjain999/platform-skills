#!/usr/bin/env bash
# Runs the tests of the CloudFront example edge functions.
#
# Usage: bash examples/aws/aws-validate.sh
# Requires: node (the built-in test runner; no npm packages).

set -euo pipefail

if ! command -v node >/dev/null 2>&1; then
  echo "FAIL: node not found. Install Node.js: https://nodejs.org/en/download"
  exit 1
fi

cd "$(dirname "${BASH_SOURCE[0]}")"
node --test cloudfront/tests/edge-functions.test.js
echo "All AWS example checks passed"
