#!/bin/sh
# Sends test SQLi/XSS payloads through the WAF so ModSecurity has something
# to block. Used standalone or called from smoke-test.sh.
#
# Usage:
#   ./generate-traffic.sh [WAF_URL] [ROUNDS]
#
# Each round sends one SQLi payload and one XSS payload, so ROUNDS=6 sends
# 12 requests total.

set -e

WAF_URL="${1:-http://localhost:${WAF_PORT:-80}}"
ROUNDS="${2:-6}"

echo "Sending ${ROUNDS} round(s) of SQLi/XSS test traffic to ${WAF_URL} ..."

i=1
while [ "$i" -le "$ROUNDS" ]; do
  curl -s -o /dev/null -w "  [%{http_code}] round ${i} — SQLi payload\n" \
    "${WAF_URL}/?id=1' OR '1'='1"
  curl -s -o /dev/null -w "  [%{http_code}] round ${i} — XSS payload\n" \
    "${WAF_URL}/?q=<script>alert(1)</script>"
  i=$((i + 1))
done

echo "Done. Mostly 403s here means ModSecurity is blocking correctly."
