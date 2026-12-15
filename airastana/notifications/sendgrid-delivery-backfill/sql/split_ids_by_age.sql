-- Split ProviderMessageIDs into "SendGrid can still answer" vs "too old".
-- Adjust table/column names to match your schema before running.

DECLARE @HistoryDays int = 30;

-- Recent enough for Activity / Email Logs API
SELECT d.ProviderMessageID, d.CreatedAt  -- or your send-time column
FROM dbo.deliveries AS d
WHERE d.ProviderMessageID IS NOT NULL
  AND d.CreatedAt >= DATEADD(day, -@HistoryDays, SYSUTCDATETIME());

-- Too old: SendGrid will return not_found; use local event store / bounce mailbox / mark unknown
SELECT d.ProviderMessageID, d.CreatedAt
FROM dbo.deliveries AS d
WHERE d.ProviderMessageID IS NOT NULL
  AND d.CreatedAt < DATEADD(day, -@HistoryDays, SYSUTCDATETIME());
