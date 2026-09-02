# WAF log monitoring (Alloy + Loki + Grafana)

Adds log shipping, dashboards, and alerting on top of the existing `waf`
service. Nothing in the WAF container itself changes — Alloy just reads the
same `./logs/waf` volume it already writes to.

## Layout added

```
modsec-waf-proxy/
├── docker-compose.yml          (replace with the merged version)
├── conf/
│   ├── alloy-config.river      (Alloy: tails logs, ships to Loki)
│   └── loki-config.yaml        (Loki: filesystem storage, single binary)
├── grafana/
│   ├── provisioning/
│   │   ├── datasources/loki.yml
│   │   ├── dashboards/dashboard.yml
│   │   └── alerting/
│   │       ├── contact-points.yaml        (Telegram contact point)
│   │       ├── notification-policies.yaml (routes alerts to Telegram)
│   │       └── rules.yaml                 (the "WAF 403 Spike" rule)
│   └── dashboards/
│       └── waf-modsecurity.json
├── docs/
│   ├── README.md                (docs index)
│   ├── architecture.md          (data flow, what each Loki label means)
│   ├── testing.md                (how to verify the pipeline works)
│   ├── alerting.md               (Telegram alert setup, in full)
│   └── troubleshooting.md        (known gotchas)
└── tests/
    ├── generate-traffic.sh       (fires SQLi/XSS test payloads at the WAF)
    └── smoke-test.sh             (end-to-end pipeline check)
```

## Setup

1. Copy `conf/alloy-config.river`, `conf/loki-config.yaml`, the `grafana/`
   folder, `docs/`, and `tests/` into your existing project, alongside your
   current `conf/` files.
2. Replace `docker-compose.yml` with the merged version here (your `waf`
   service definition is unchanged — three services were added below it).
3. Add to `.env`:
   ```
   # optional, both have defaults
   GRAFANA_PORT=3000
   GRAFANA_ADMIN_PASSWORD=change-me

   # required only if you want the Telegram alert — see docs/alerting.md
   TELEGRAM_BOT_TOKEN=123456789:AAExampleTokenGoesHere
   TELEGRAM_CHAT_ID=123456789
   ```
4. Start everything:
   ```
   docker compose up -d --build
   ```
5. Open Grafana at `http://localhost:3000` (user `admin`, password from
   `GRAFANA_ADMIN_PASSWORD`). The Loki datasource, the "WAF" dashboard
   folder, and the Telegram alert rule are all provisioned automatically —
   no manual setup, aside from the Telegram bot token/chat ID above.
6. Verify it's actually working:
   ```
   chmod +x tests/*.sh
   ./tests/smoke-test.sh
   ```
   See [`docs/testing.md`](./docs/testing.md) for what each check means and
   what to do if one fails.

## Docs

- [`docs/architecture.md`](./docs/architecture.md) — how a request flows
  from nginx → Alloy → Loki → Grafana, and what each Loki label means.
- [`docs/testing.md`](./docs/testing.md) — verifying the pipeline, manually
  or via `tests/`.
- [`docs/alerting.md`](./docs/alerting.md) — the Telegram alert in full:
  bot setup, tuning the threshold, and its one known limitation.
- [`docs/troubleshooting.md`](./docs/troubleshooting.md) — known gotchas
  (dashboard panels, retention, log rotation, default passwords, etc).

## Notes

- Storage is local filesystem (`loki-data` volume), fine for a single-node
  portfolio/lab setup. For anything long-lived, swap the `storage` block in
  `loki-config.yaml` for S3/GCS and increase `retention_period` — and see
  `docs/troubleshooting.md` for a retention gotcha worth checking either way.
- `rule_id` becomes a Loki label via the regex stage in `alloy-config.river`
  — that's what powers the "Top triggered rule IDs" panel *and* the
  "WAF 403 Spike" alert rule. If ModSecurity's log line format changes,
  adjust that regex first.
- Generate test traffic with `./tests/generate-traffic.sh`, or the existing
  SQLi/XSS curl commands from the main `modsec-waf-proxy` README, to see the
  dashboard populate and the alert rule trip.
