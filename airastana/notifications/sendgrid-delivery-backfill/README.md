# SendGrid delivery backfill

## Problem

`dbo.deliveries` has many rows with `ProviderMessageID` but missing/wrong `providerstatus`.  
`sync_sendgrid_delivery.py` (in the local `ews-reader` project) can fill status **only** for messages still inside SendGrid’s ~**30‑day** activity/logs window.

Mail from ~**5 months ago** returns `not_found`. That is expected. SendGrid does not keep per-message delivery that long.

## Docs

- [OLD_DELIVERY_STATUS_OPTIONS.md](./OLD_DELIVERY_STATUS_OPTIONS.md) — recovery options for old records and the forward-looking Event Webhook design
- [sql/split_ids_by_age.sql](./sql/split_ids_by_age.sql) — example: join ids to send time and split recent vs expired
- [sql/mark_unknown_expired.sql](./sql/mark_unknown_expired.sql) — optional dry-run/apply to mark unknowable old rows

## Practical next step

1. Do **not** full-run the 886k file against SendGrid Activity.
2. Check whether Event Webhook events, bounce mailbox, or notify logs exist (see options doc).
3. For ids with send time ≤ 30 days, keep using `sync_sendgrid_delivery.py`.
