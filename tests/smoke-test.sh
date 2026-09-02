#!/bin/sh
# End-to-end smoke test for the WAF log monitoring stack.
# Checks containers -> Loki -> Grafana dashboard -> Grafana alert rule.
#
# Usage:
#   ./smoke-test.sh
#
# Reads (all optional, same defaults as .env):
#   WAF_PORT, GRAFANA_PORT, GRAFANA_ADMIN_PASSWORD

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

WAF_URL="${WAF_URL:-http://localhost:${WAF_PORT:-80}}"
LOKI_URL="${LOKI_URL:-http://localhost:3100}"
GRAFANA_URL="${GRAFANA_URL:-http://localhost:${GRAFANA_PORT:-3000}}"
GRAFANA_USER="${GRAFANA_USER:-admin}"
GRAFANA_PASSWORD="${GRAFANA_ADMIN_PASSWORD:-admin}"

pass() { printf '  [PASS] %s\n' "$1"; }
fail() { printf '  [FAIL] %s\n' "$1"; exit 1; }

echo "== 1. Containers =="
for svc in waf waf-alloy waf-loki waf-grafana; do
  if docker ps --format '{{.Names}}' | grep -q "^${svc}\$"; then
    pass "$svc is running"
  else
    fail "$svc is not running — try: docker compose up -d"
  fi
done

echo "== 2. Loki is ready =="
if curl -sf "${LOKI_URL}/ready" > /dev/null; then
  pass "Loki /ready responded"
else
  fail "Loki did not respond at ${LOKI_URL}/ready"
fi

echo "== 3. Grafana is healthy =="
if curl -sf "${GRAFANA_URL}/api/health" > /dev/null; then
  pass "Grafana /api/health responded"
else
  fail "Grafana did not respond at ${GRAFANA_URL}/api/health"
fi

echo "== 4. Generating test WAF traffic =="
"${SCRIPT_DIR}/generate-traffic.sh" "$WAF_URL" 6 > /dev/null
pass "sent test SQLi/XSS traffic to ${WAF_URL}"

echo "== 5. Waiting for logs to reach Loki (10s) =="
sleep 10

echo "== 6. Checking Loki ingested blocked-request logs =="
QUERY='sum(count_over_time({job="waf-error"} |= "ModSecurity:" |= "Access denied" [5m]))'
ENCODED_QUERY=$(printf '%s' "$QUERY" | sed 's/ /%20/g; s/"/%22/g; s/{/%7B/g; s/}/%7D/g')
RESULT=$(curl -sf "${LOKI_URL}/loki/api/v1/query?query=${ENCODED_QUERY}") || RESULT=""
COUNT=$(printf '%s' "$RESULT" | grep -o '"value":\[[^]]*\]' | head -1 | grep -o '[0-9.]*$')

IS_POSITIVE=$(printf '%s' "${COUNT:-0}" | awk '{ if ($1+0 > 0) print "yes"; else print "no" }')
if [ "$IS_POSITIVE" = "yes" ]; then
  pass "Loki shows ${COUNT} blocked request(s) in the last 5 minutes"
else
  fail "Loki query returned no blocked-request count — check conf/alloy-config.river regex stages, or see docs/troubleshooting.md"
fi

echo "== 7. Checking the WAF dashboard is provisioned =="
DASH=$(curl -sf -u "${GRAFANA_USER}:${GRAFANA_PASSWORD}" "${GRAFANA_URL}/api/search?query=WAF") || DASH=""
if printf '%s' "$DASH" | grep -q "waf-modsecurity"; then
  pass "waf-modsecurity dashboard found"
else
  fail "dashboard not found via Grafana API — check grafana/provisioning/dashboards/dashboard.yml"
fi

echo "== 8. Checking the alert rule is provisioned =="
RULE=$(curl -sf -u "${GRAFANA_USER}:${GRAFANA_PASSWORD}" "${GRAFANA_URL}/api/v1/provisioning/alert-rules/waf-403-spike") || RULE=""
if printf '%s' "$RULE" | grep -q '"uid":"waf-403-spike"'; then
  pass "WAF 403 Spike alert rule found"
else
  fail "alert rule not found — check grafana/provisioning/alerting/rules.yaml"
fi

echo
echo "All smoke tests passed."
echo "(This confirms the pipeline moves data end-to-end — it does not confirm"
echo " the Telegram message actually arrived. Check your bot chat for that,"
echo " or see docs/alerting.md.)"
