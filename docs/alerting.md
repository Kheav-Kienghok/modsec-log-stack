# Alerting: Telegram notification on a 403 spike

Grafana Alerting has a built-in Telegram contact point (no extra service
needed) — it calls the Telegram Bot API directly. This stack provisions it
entirely as code, same as the datasource and dashboard.

## Files involved

```
grafana/provisioning/
├── alerting/
│   ├── contact-points.yaml        # the Telegram contact point
│   ├── notification-policies.yaml # routes alerts to that contact point
│   └── rules.yaml                 # the "WAF 403 Spike" rule itself
└── datasources/
    └── loki.yml                   # needs a fixed `uid: loki` — the alert
                                    # rule references it by that uid
```

## One-time setup

1. **Create a Telegram bot**: message **@BotFather** on Telegram → `/newbot`
   → follow the prompts → copy the bot token it gives you.
2. **Get a chat ID**: send your new bot any message, then open
   `https://api.telegram.org/bot<YOUR_TOKEN>/getUpdates` in a browser — the
   JSON response has `message.chat.id`. For a group instead of a DM, add the
   bot to the group first, send a message there, and look for the group's
   (negative) chat ID in the same response.
3. **Add both to `.env`**:
   ```
   TELEGRAM_BOT_TOKEN=123456789:AAExampleTokenGoesHere
   TELEGRAM_CHAT_ID=123456789
   ```
4. **Pass them into the Grafana container** — already wired in
   `docker-compose.yml`:
   ```yaml
   environment:
     TELEGRAM_BOT_TOKEN: ${TELEGRAM_BOT_TOKEN}
     TELEGRAM_CHAT_ID: ${TELEGRAM_CHAT_ID}
   ```
5. `docker compose up -d --build`, then confirm it's wired: **Grafana →
   Alerting → Contact points → telegram-waf-alerts → Test**. This sends a
   dummy notification straight to your bot without needing real WAF traffic.

## What the rule actually checks

`rules.yaml` sums `count_over_time` of lines matching
`{job="waf-error"} |= "ModSecurity:" |= "Access denied"` over a 5-minute
window, evaluated every 1 minute, and fires if that count is greater than 5.

Tuning:
- **Threshold** (`5`, in `rules.yaml` under the `C` query's `evaluator.params`) —
  raise it if your normal traffic (scanners, bots) naturally trips a few 403s
  and you only want to know about real bursts.
- **`repeat_interval`** (`15m`, in `notification-policies.yaml`) — how often
  you'll be re-notified while the alert stays firing. Lower it for tighter
  cadence, raise it to avoid notification fatigue during a sustained attack.
- **`interval`** (`1m`, in `rules.yaml`) — how often the rule is evaluated at
  all; this is also roughly your detection latency.

## Verifying it end-to-end

```bash
./tests/generate-traffic.sh http://localhost 6
```
sends enough requests to cross the default threshold. Watch **Grafana →
Alerting → Alert rules** for `WAF 403 Spike` to go `Pending` → `Firing`, and
check Telegram for the message.

## Known limitation

If `parse_mode: HTML` is set (it is, in `contact-points.yaml`) and a message
template produces something long enough to get truncated by Telegram,
truncation can land mid-tag and make the message invalid, which fails the
whole notification rather than just sending a cut-off message. The default
template here is short (alert name + one summary line) so this shouldn't
bite — but if you add more detail to the message template later, keep it
short or drop `parse_mode: HTML`.
