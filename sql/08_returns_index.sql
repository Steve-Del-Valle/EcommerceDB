/* ============================================================
   EcommerceDB
   Script 08: Additional Index for Returns Analysis
   Target: SQL Server 2022
   ============================================================
   Depends on: 00, 01, 02, 05, 07

   usp_GetReturnsByReason filters on Return.ReturnDate, which
   didn't have an index yet (script 05 only indexed the FK
   columns on Return). Added here rather than editing script 05
   directly, so each script's execution stays a clean, additive
   record of the schema's evolution.
   ============================================================ */

USE EcommerceDB;
GO

DROP INDEX IF EXISTS IX_Return_ReturnDate ON dbo.[Return];
CREATE INDEX IX_Return_ReturnDate ON dbo.[Return] (ReturnDate);
GO

PRINT 'Script 08 complete: IX_Return_ReturnDate created.';
GO
