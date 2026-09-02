# Testing / verifying the stack

There's no application code here to unit-test — this is a log pipeline, so
"testing" means confirming each hop actually moves data: nginx writes logs →
Alloy ships them → Loki stores them → Grafana can query and alert on them.

The scripts in [`../tests/`](../tests/) automate the checks below. Run the
manual steps first if something's not working, so you know which hop broke.

## Automated smoke test

```bash
./tests/smoke-test.sh
```

This checks, in order:
1. All four containers (`waf`, `waf-alloy`, `waf-loki`, `waf-grafana`) are running.
2. Loki responds on `/ready`.
3. Grafana responds on `/api/health`.
4. Sends test SQLi/XSS traffic through the WAF (via `tests/generate-traffic.sh`).
5. Waits a few seconds for the log lines to reach Loki.
6. Queries Loki directly to confirm blocked-request logs actually landed,
   with the `rule_id`/`client_ip` labels attached.
7. Confirms the `waf-modsecurity` dashboard is provisioned in Grafana.
8. Confirms the `WAF 403 Spike` alert rule is provisioned in Grafana.

It exits non-zero on the first failed check, with a `[FAIL]` line telling you
which step broke.

Environment variables it reads (all optional, same defaults as `.env`):
`WAF_PORT`, `GRAFANA_PORT`, `GRAFANA_ADMIN_PASSWORD`.

## Generating test traffic on its own

```bash
./tests/generate-traffic.sh                      # 6 rounds against localhost
./tests/generate-traffic.sh http://localhost 20   # 20 rounds, custom URL
```

Each round sends one SQLi payload and one XSS payload. With the default CRS
rules, you should see mostly `403` status codes printed — that's ModSecurity
blocking them, which is the expected/correct outcome, not a failure.

## Manual verification (when you want to see it, not just check it)

1. **nginx is logging** — `tail -f logs/waf/error.log` while you send a
   request; you should see nginx error lines, and a `ModSecurity: Access
   denied` line for a blocked request.
2. **Alloy is shipping** — `docker compose logs -f alloy`; no errors about
   failing to reach `loki:3100`.
3. **Loki has the data** — open Grafana → Explore → Loki datasource → run
   `{job="waf-error"} |= "ModSecurity:"` and confirm log lines appear with
   `rule_id` / `client_ip` / `severity` visible as labels on the left.
4. **Dashboard renders** — open the `WAF - ModSecurity Overview` dashboard
   and confirm the panels aren't empty (see
   [troubleshooting.md](./troubleshooting.md) if a panel looks wrong rather
   than just empty).
5. **Alert fires** — run `./tests/generate-traffic.sh http://localhost 6` (or
   more, if you've raised the threshold), then check **Grafana → Alerting →
   Alert rules → WAF 403 Spike** — it should move to `Pending` then `Firing`
   within the rule's evaluation interval (1m by default), and a message
   should arrive in Telegram. See [alerting.md](./alerting.md) if it doesn't.

## What "passing" doesn't tell you

The smoke test confirms the pipeline moves data end-to-end with today's
ModSecurity log format. It does **not** confirm your ModSecurity rules are
tuned correctly, that retention is actually purging old data after a week, or
that the Telegram bot token is still valid weeks from now — those are worth
re-checking periodically, not just once at setup.
