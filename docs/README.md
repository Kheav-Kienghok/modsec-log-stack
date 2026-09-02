# Documentation

Extra docs for the WAF log monitoring stack, beyond the setup steps in the
[root README](../README.md).

| Doc | What it covers |
|---|---|
| [architecture.md](./architecture.md) | How a request flows from nginx → Alloy → Loki → Grafana, and what each label means |
| [testing.md](./testing.md) | How to verify the stack is actually working, manually or via the scripts in `../tests/` |
| [alerting.md](./alerting.md) | Setting up the Telegram alert for a burst of 403s |
| [troubleshooting.md](./troubleshooting.md) | Known gotchas and how to check for them |

## Quick links

- Grafana: `http://localhost:${GRAFANA_PORT:-3000}`
- Loki (direct API, mostly for debugging): `http://localhost:3100`
- Test scripts: [`../tests/`](../tests/)
