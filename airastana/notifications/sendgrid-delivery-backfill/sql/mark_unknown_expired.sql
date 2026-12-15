-- Optional: mark rows older than SendGrid retention when no local event source exists.
-- Dry run first (apply_updates = 0). Change to 1 only after counts look right.
-- Adjust status/notice values and column names to match your conventions.

SET NOCOUNT ON;

IF OBJECT_ID('tempdb..#sg_apply') IS NOT NULL DROP TABLE #sg_apply;
CREATE TABLE #sg_apply (apply_updates bit NOT NULL);
INSERT INTO #sg_apply (apply_updates) VALUES (0);  -- set to 1 to apply

DECLARE @HistoryDays int = 30;
DECLARE @Status nvarchar(64) = N'unknown_expired_provider_history';
DECLARE @Notice nvarchar(400) = N'SendGrid activity/logs retention (~30 days) expired; delivery status not recoverable from provider.';

SELECT
    COUNT_BIG(*) AS candidate_rows
FROM dbo.deliveries AS d
WHERE d.ProviderMessageID IS NOT NULL
  AND d.CreatedAt < DATEADD(day, -@HistoryDays, SYSUTCDATETIME())
  AND (
        d.providerstatus IS NULL
     OR d.providerstatus IN (N'', N'processed', N'unknown', N'not_found')
      );

IF (SELECT apply_updates FROM #sg_apply) = 1
BEGIN
    UPDATE d
    SET
        d.providerstatus = @Status,
        d.providerstatusnotice = @Notice
    FROM dbo.deliveries AS d
    WHERE d.ProviderMessageID IS NOT NULL
      AND d.CreatedAt < DATEADD(day, -@HistoryDays, SYSUTCDATETIME())
      AND (
            d.providerstatus IS NULL
         OR d.providerstatus IN (N'', N'processed', N'unknown', N'not_found')
          );

    SELECT @@ROWCOUNT AS rows_updated;
END
ELSE
BEGIN
    SELECT CAST(0 AS int) AS rows_updated, N'Dry run only (apply_updates = 0)' AS note;
END
