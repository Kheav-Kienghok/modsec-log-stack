# Architecture

## Data flow

```
┌────────┐   access.log   ┌───────┐   push   ┌──────┐   query   ┌─────────┐
│  nginx │ ─────────────▶ │ Alloy │ ───────▶ │ Loki │ ────────▶ │ Grafana │
│ (waf)  │   error.log    │       │  (HTTP)  │      │  (HTTP)   │         │
└────────┘                └───────┘          └──────┘           └────┬────┘
                                                                       │
                                                                 alert fires
                                                                       │
                                                                       ▼
                                                                  Telegram
```

- **nginx (`waf` service)** writes two files into `./logs/waf`, shared with Alloy
  via a bind mount: `access.log` (every request) and `error.log` (nginx errors
  *and* ModSecurity denial messages — ModSecurity logs through nginx's error
  log, it doesn't have its own file in this setup).
- **Alloy** tails both files (`conf/alloy-config.river`) and labels each line
  with `job` (`waf-access` or `waf-error`) before pushing to Loki. For
  `waf-error` lines that contain `ModSecurity:`, it additionally extracts
  `client_ip`, `rule_id`, `severity`, and `message`/`uri` out of the raw
  ModSecurity log line via regex, and turns them into Loki labels.
- **Loki** stores everything, indexed by those labels, retained for
  `retention_period` (`conf/loki-config.yaml`, default 7 days).
- **Grafana** queries Loki with LogQL for the dashboard panels, and the
  provisioned alert rule (`grafana/provisioning/alerting/rules.yaml`) runs the
  same kind of query on a schedule to decide whether to fire.
- **Telegram** receives the alert via Grafana's built-in Telegram contact
  point — no extra bot-hosting service needed, Grafana calls the Telegram Bot
  API directly.

## Why labels matter here

Everything downstream (dashboard panels, the alert rule) depends on Alloy's
regex stages successfully extracting `rule_id`, `client_ip`, and `severity`
from the ModSecurity log line. If ModSecurity's log format ever changes (e.g.
a different nginx connector version, or an OWASP CRS upgrade that changes the
tag format), those regexes in `conf/alloy-config.river` are the first thing to
check — see [troubleshooting.md](./troubleshooting.md).

## Why `waf-error`, not a dedicated ModSecurity log

ModSecurity (compiled into nginx via the connector) writes its audit messages
through nginx's own error log rather than a separate file, which is why
`job="waf-error"` carries both ordinary nginx errors and ModSecurity denials.
The `|= "ModSecurity:"` line filter in every query is what separates the two.
