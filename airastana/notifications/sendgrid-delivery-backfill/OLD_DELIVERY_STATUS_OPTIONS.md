# Recovering SendGrid delivery status for old records

## Bottom line

SendGrid **cannot** return per-message delivery status for mail older than about **30 days**.

Your ~5‑month‑old `ProviderMessageID` rows will keep returning `not_found` from:

- Email Activity API (`GET /v3/messages/{id}`)
- Email Logs API (`POST /v3/logs`, `GET /v3/logs/{id}`)
- Console Activity / CSV export

Twilio documents a hard **30‑day** retention. It cannot be extended. After that, event data is gone from SendGrid unless **you** stored it.

So `sync_sendgrid_delivery.py` is the right tool only for **recent** ids (inside the 30‑day window). It is not a backfill tool for 5‑month‑old traffic.

---

## What “delivery value” actually means

| Source | What you get | Age limit |
| --- | --- | --- |
| SendGrid Mail Send API response (`202`) | Only “accepted by SendGrid”, **not** inbox delivery | At send time only |
| SendGrid Event Webhook (`delivered`, `bounce`, `dropped`, …) | Real final status | Only if **you** stored the events |
| SendGrid Activity / Logs | Same events | **≤ 30 days** |
| Bounce / DSN mailbox (Exchange / EWS) | Failures only (bounce, some blocks) | As long as the mailbox retained the mail |
| Nothing stored | Status is **unknowable** | — |

Successful **delivered** for 5‑month‑old mail cannot be reconstructed from SendGrid today if events were not saved.

---

## Options (pick what you still have)

### Option A — Event webhook / event store (best if it exists)

Search for anywhere events were already persisted:

- Table or collection that stores SendGrid webhook JSON
- Object storage (S3 / Azure Blob) with event dumps
- SIEM / log platform (Splunk, ELK, Datadog) with webhook POSTs
- An older integration that wrote `delivered` / `bounce` into `dbo.deliveries` or a side table

If you find raw events with `sg_message_id` (or the short id prefix that matches `ProviderMessageID`):

1. Export events for the backfill period.
2. Map final event → `providerstatus` (`delivered`, `bounce`, `dropped`, …).
3. Generate the same style of update SQL as `MessageIDs.update.sql`, matching on `ProviderMessageID`.

**This is the only path that can restore true delivered/bounce for old successful sends.**

### Option B — Bounce / failure mailbox via EWS (`ews-reader`)

If NDRs / bounce messages land in an Exchange mailbox:

1. Use EWS to read that mailbox for the backfill date range.
2. Parse bounce DSNs for original message-id / recipient / diagnostic code.
3. Update `dbo.deliveries` to a failure status where a bounce is found.

**Limits:** this usually finds **failures**, not confirms **delivered**. Rows with no bounce stay unknown (not “delivered”).

### Option C — Sending-app / notify DB logs

If the notify/send service logged SendGrid events, API callbacks, or a status column at the time:

- Export those logs for the period.
- Join to `ProviderMessageID`.
- Build the update SQL from that join.

### Option D — Accept unknown for the old cohort

For ids older than 30 days with no local event store:

- Leave `providerstatus` unchanged, **or**
- Set an explicit value such as `unknown_expired_provider_history` / notice text that SendGrid retention expired.

Do **not** run the full 886k SendGrid lookup expecting useful statuses — you will mostly get `not_found` and ~25 hours of wasted API calls.

### Option E — Ask Twilio/SendGrid account team (unlikely)

Worth one ask if you are on an enterprise contract. For normal plans, 5‑month per-message history is not available. Do not block on this.

---

## Recommended plan

### Immediate (old 886k file)

1. **Stop** full-file SendGrid Activity lookups for 5‑month‑old ids.
2. Inventory local sources (webhook DB, blob, SIEM, bounce mailbox, notify logs) — Option A/B/C.
3. If none exist → Option D for that cohort; document that delivery is unknowable.

### Split the CSV by age (if you have send timestamps)

| Cohort | Action |
| --- | --- |
| Sent ≤ 30 days ago | Run `sync_sendgrid_delivery.py` (SendGrid Activity/Logs) |
| Sent > 30 days ago | Use Option A/B/C, or mark unknown |

If the CSV is **only** ids with no dates, join to `dbo.deliveries` (or the send table) on `ProviderMessageID` to get `CreatedAt` / send time, then filter.

### Going forward (so this never happens again)

1. Enable SendGrid **Event Webhook** (HTTPS endpoint).
2. Persist every event into your DB (or blob + loader), keyed by `sg_message_id` / `ProviderMessageID`.
3. On each final event, update `dbo.deliveries.providerstatus` (+ notice) in near real time.
4. Keep Activity/Logs API only for **ad‑hoc** troubleshooting inside 30 days — not as system of record.

Minimal event types to store: `processed`, `delivered`, `deferred`, `bounce`, `dropped`, `blocked`, `spamreport`.

---

## Decision checklist

Answer these; they pick the build:

1. Was a SendGrid Event Webhook ever configured for this sending account/subuser?
2. If yes, where did events go (URL → which system/table)?
3. Is there a bounce/NDR mailbox we can read with EWS?
4. Does `dbo.deliveries` (or related tables) already have send timestamp + any status/notice fields?
5. For old rows with no evidence, is “leave as-is” or “mark unknown” preferred?

---

## What not to do

- Do not expect SendGrid API/CSV to recover 5‑month‑old delivery.
- Do not run the full 886k Activity sync hoping a subset will match — without an age filter it burns time and still leaves old rows empty.
- Do not treat Mail Send `202` as proof of inbox delivery.
