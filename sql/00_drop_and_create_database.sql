/* ============================================================
   EcommerceDB
   Script 00: Drop & Create Database
   Target: SQL Server 2022
   ============================================================
   Purpose: Fully drops EcommerceDB (if it exists) and recreates
   it fresh. Run this first, before 01_database_and_lookups.sql,
   any time you want to rebuild from a clean slate.

   Note: you cannot drop a database while your active connection
   context is inside it, so this switches to master first. The
   SINGLE_USER WITH ROLLBACK IMMEDIATE forces out any lingering
   connections (e.g. a leftover query tab) so the drop doesn't
   hang or fail on "database in use."
   ============================================================ */

USE master;
GO

IF DB_ID('EcommerceDB') IS NOT NULL
BEGIN
    ALTER DATABASE EcommerceDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE EcommerceDB;
END
GO

CREATE DATABASE EcommerceDB;
GO

PRINT 'Script 00 complete: EcommerceDB dropped (if existed) and recreated fresh.';
GO
