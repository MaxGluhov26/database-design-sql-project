/* =============================================================================
   SocksRock - 00_build_all.sql
   Builds the whole project from scratch: schema, data, views, queries,
   functions, triggers and stored procedures.

   Run in SQLCMD mode from the sql folder, for example:
       sqlcmd -S localhost -E -C -i 00_build_all.sql
   (In SSMS: Query > SQLCMD Mode, then execute.)
   Tested on SQL Server 2022.
   ============================================================================= */
:on error exit
:r 01_schema.sql
:r 02_seed_data.sql
:r 03_views.sql
:r 04_business_queries.sql
:r 05_functions.sql
:r 06_triggers.sql
:r 07_stored_procedures.sql
:r 08_data_quality_checks.sql
