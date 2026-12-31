# Azure Data Factory | Reconcile payment settlements

A refund arrives after capture, and a copy fails partway through. Which balance can finance safely report?

This sandbox keeps the last published window visible while a retry fills missing rows. Four synthetic events across three payments yield **₹1,170 net**. Replaying the window should leave the same four rows.

## Pipeline

1. **Bounds** reads the last published sequence and the highest available source sequence. Sequence gaps are valid.
2. **CopyWindow** upserts events in (low, high] by event sequence. Capture and refund have separate keys even when their payment ID matches.
3. **Reconcile** checks both directions with SQL EXCEPT, then advances the checkpoint under a lock. A stale run cannot regress it. Reporting reads PublishedNet rather than partial ledger rows.

## Run the sandbox

Run `python test_pipeline.py` from the repository root for 12 offline checks. These inspect JSON wiring and a Python contract model. They do not execute T-SQL or the Azure runtime.

For a cloud trial, use an isolated database and Data Factory. Azure usage may incur costs.

- Execute [setup.sql](setup.sql) once with a client that supports GO. Create an Azure SQL Database linked service named SandboxSql using managed identity. Grant the runtime read access to the feed, control and ledger, insert/update on the ledger and execute on dbo.CommitWindow. Confirm connectivity and temporary table permissions.
- Create two Azure SQL datasets and a pipeline using the matching filenames. Paste the JSON objects in their respective code editors. Validate, then debug SettlementIncremental. All three activities must succeed.
- Run the checks below. Expect 5, 4 and 117000 respectively. Run again without new data and compare.

```sql
SELECT last_seq FROM dbo.BatchControl;
SELECT COUNT(*) FROM dbo.SettlementLedger;
SELECT net_paise FROM dbo.PublishedNet;
```

**Failure exercise.** Append `INSERT dbo.SettlementFeed VALUES(6,'PAY-D',8000,'CAPTURED');` then call `EXEC dbo.CommitWindow 5,6;` before copying. Expect error 51001. The checkpoint stays at 5. Run the pipeline and expect 125000 paise.

## Operating assumptions

One writer, positive immutable sequences visible in commit order, full settlement events in INR and no historical edits. An identity column alone cannot guarantee commit order. For late lower keys or mutable records use CDC or a durable ingestion offset. Reconcile by currency before combining feeds. Give reporting users access to the view only. Track checkpoint lag, retry count and reconciliation failures.

[Microsoft incremental copy pattern](https://learn.microsoft.com/azure/data-factory/tutorial-incremental-copy-multiple-tables-portal) · [Engineering portfolio](https://github.com/SinghKetanKumar)
