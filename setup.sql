-- Run once in an empty Azure SQL sandbox. Amounts are integer paise.
CREATE TABLE dbo.SettlementFeed(
    seq bigint PRIMARY KEY, payment varchar(30) NOT NULL,
    paise bigint NOT NULL CHECK(paise > 0), state varchar(12) NOT NULL
    CHECK(state IN ('CAPTURED','REFUNDED')));
CREATE TABLE dbo.SettlementLedger(
    seq bigint PRIMARY KEY, payment varchar(30) NOT NULL,
    paise bigint NOT NULL, state varchar(12) NOT NULL);
CREATE TABLE dbo.BatchControl(
    id int PRIMARY KEY CHECK(id=1), last_seq bigint NOT NULL);
INSERT dbo.BatchControl VALUES(1,0);
INSERT dbo.SettlementFeed VALUES
(1,'PAY-A',125000,'CAPTURED'),(2,'PAY-B',75000,'CAPTURED'),
(3,'PAY-A',125000,'REFUNDED'),(5,'PAY-C',42000,'CAPTURED');
GO
CREATE PROCEDURE dbo.CommitWindow @low bigint, @high bigint AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;
    DECLARE @current bigint;
    SELECT @current=last_seq FROM dbo.BatchControl WITH (UPDLOCK,HOLDLOCK) WHERE id=1;
    IF @current IS NULL OR @high<@low OR @current NOT IN (@low,@high)
        THROW 51000,'Stale or invalid batch',1;
    IF EXISTS (
        SELECT seq,payment,paise,state FROM dbo.SettlementFeed WHERE seq>@low AND seq<=@high
        EXCEPT
        SELECT seq,payment,paise,state FROM dbo.SettlementLedger WHERE seq>@low AND seq<=@high
    ) OR EXISTS (
        SELECT seq,payment,paise,state FROM dbo.SettlementLedger WHERE seq>@low AND seq<=@high
        EXCEPT
        SELECT seq,payment,paise,state FROM dbo.SettlementFeed WHERE seq>@low AND seq<=@high
    ) THROW 51001,'Source and ledger differ',1;
    UPDATE dbo.BatchControl SET last_seq=@high WHERE id=1;
    COMMIT;
END;
GO
CREATE VIEW dbo.PublishedNet AS
SELECT SUM(CASE WHEN state='REFUNDED' THEN -paise ELSE paise END) AS net_paise
FROM dbo.SettlementLedger WHERE seq <= (SELECT last_seq FROM dbo.BatchControl WHERE id=1);
GO
