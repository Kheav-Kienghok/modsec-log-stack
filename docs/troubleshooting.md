# Troubleshooting

## "Top Triggered Rule IDs" / "Top Attacker IPs" show one row per timestamp instead of a ranked list

The underlying query (`topk(...)`) is correct, but without an **instant**
query type, Grafana runs it as a *range* query and returns one row per
evaluation step per series. Fix: the query needs `"queryType": "instant"`
and `"instant": true` set (already the case in the dashboard shipped with
this repo — if you're seeing this, check whether a local edit reverted it).

## Severity panel only shows one category

This isn't a bug in the panel — the regex in `conf/alloy-config.river`
(`\[severity "(?P<severity>[0-9]+)"\]`) correctly extracts whatever numeric
severity ModSecurity logged. If your test traffic only trips one or two CRS
rules, you'll only ever see one severity value. Send a wider variety of
attack payloads to see the breakdown spread out — it's a data-variety issue,
not an extraction bug.

## A stat panel (e.g. "Total Requests") renders red when nothing's wrong

Grafana's default stat-panel threshold is green-below-80,
red-above-80 when no explicit `thresholds` are set. A busy but healthy
request count can cross that default and render red. Set an explicit
`fieldConfig.thresholds` on the panel (already done in the dashboard shipped
here) rather than relying on the default.

## Editing a dashboard in the Grafana UI, and the change disappears later

`grafana/provisioning/dashboards/dashboard.yml` has `allowUiUpdates: true`,
which lets you edit in the UI — but on the next `updateIntervalSeconds`
reload (default 30s), Grafana treats the JSON file as the source of truth and
silently reverts your UI edit. Either edit `waf-modsecurity.json` directly and
let it reprovision, or set `allowUiUpdates: false` to block UI edits outright
so this doesn't happen unnoticed.

## Retention doesn't seem to be deleting old data

`conf/loki-config.yaml` sets `retention_period: 168h` with
`compactor.retention_enabled: true`. This is normally sufficient with the
filesystem store, but it's worth actually checking after a week rather than
assuming — watch the `waf-loki` container logs around the retention window,
and confirm the `loki-data` volume size isn't just growing indefinitely.

## Alloy stops picking up new log lines after a while

Alloy tails `/var/log/nginx/access.log` and `error.log` by path. If those
files ever get rotated (e.g. `logrotate` with `copytruncate` disabled), the
inode can change under Alloy and it may lose track depending on rotation
strategy. Nothing in this repo currently handles log rotation — if you add
it, verify Alloy keeps shipping afterward.

## Telegram alert never arrives

- Check **Grafana → Alerting → Contact points → Test** first — it isolates
  whether the problem is the Telegram integration itself vs. the alert rule
  never firing.
- Confirm `TELEGRAM_BOT_TOKEN` / `TELEGRAM_CHAT_ID` are actually present
  inside the Grafana container: `docker compose exec grafana printenv | grep
  TELEGRAM`. If empty, `.env` isn't being picked up or wasn't set before
  `docker compose up`.
- Confirm the Loki datasource has `uid: loki` set in
  `grafana/provisioning/datasources/loki.yml` — the alert rule's queries
  reference that exact uid; a mismatch means the rule silently can't query
  anything.

## Default Grafana admin password

`GRAFANA_ADMIN_PASSWORD` falls back to the literal string `admin` if it's not
set in `.env`. Fine for local/lab use, but treat it as required — not
optional — the moment this is reachable from anywhere other than your own
machine.
