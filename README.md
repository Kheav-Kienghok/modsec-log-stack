# WAF log monitoring (Alloy + Loki + Grafana)

Adds log shipping and dashboards on top of the existing `waf` service. Nothing
in the WAF container itself changes — Alloy just reads the same
`./logs/waf` volume it already writes to.

## Layout added

```
modsec-waf-proxy/
├── docker-compose.yml          (replace with the merged version)
├── conf/
│   ├── alloy-config.river      (Alloy: tails logs, ships to Loki)
│   └── loki-config.yaml        (Loki: filesystem storage, single binary)
└── grafana/
    ├── provisioning/
    │   ├── datasources/loki.yml
    │   └── dashboards/dashboard.yml
    └── dashboards/
        └── waf-modsecurity.json
```

## Setup

1. Copy `conf/alloy-config.river`, `conf/loki-config.yaml`, and the `grafana/`
   folder into your existing project, alongside your current `conf/` files.
2. Replace `docker-compose.yml` with the merged version here (your `waf`
   service definition is unchanged — three services were added below it).
3. Add to `.env` (optional, both have defaults):
   ```
   GRAFANA_PORT=3000
   GRAFANA_ADMIN_PASSWORD=change-me
   ```
4. Start everything:
   ```
   docker compose up -d --build
   ```
5. Open Grafana at `http://localhost:3000` (user `admin`, password from
   `GRAFANA_ADMIN_PASSWORD`). The Loki datasource and the "WAF" dashboard
   folder are provisioned automatically — no manual setup.

## Notes

- Storage is local filesystem (`loki-data` volume), fine for a single-node
  portfolio/lab setup. For anything long-lived, swap the `storage` block in
  `loki-config.yaml` for S3/GCS and increase `retention_period`.
- `rule_id` becomes a Loki label via the regex stage in `alloy-config.river`
  — that's what powers the "Top triggered rule IDs" panel. If ModSecurity's
  log line format changes, adjust that regex.
- Generate test traffic with the existing SQLi/XSS curl commands from the
  main README to see the dashboard populate.
