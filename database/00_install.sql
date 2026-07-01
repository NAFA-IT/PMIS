--------------------------------------------------------------------------------
-- PMIS (Project Management Information System) - Master Install Script
-- Target : Oracle Database 19c  |  Oracle APEX 24.2
-- Author : PMIS Engineering
--
-- HOW TO RUN
--   1. Connect to the CDB/PDB as a DBA (or a user with CREATE USER privilege)
--      that will own/provision the PMIS schema.
--   2. Run this script from SQL*Plus / SQLcl:
--         sqlplus sys/<pwd>@<pdb> as sysdba @00_install.sql
--   3. The script creates the PMIS schema, all objects, and seed data.
--
-- NOTE: 01_user_and_grants.sql creates the schema user. If your DBA policy
--       provisions schemas differently, run 01 manually then run the rest
--       while connected AS the PMIS user.
--------------------------------------------------------------------------------
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
WHENEVER SQLERROR CONTINUE

PROMPT ============================================================
PROMPT  PMIS INSTALL - STEP 01 : schema user + grants (run as DBA)
PROMPT ============================================================
@@01_user_and_grants.sql

PROMPT ============================================================
PROMPT  Re-connect as PMIS to build objects.
PROMPT  From here on, all objects are created in the PMIS schema.
PROMPT ============================================================
-- If you launched this as SYS, uncomment and set the password to reconnect:
-- CONNECT PMIS/<pwd>@<pdb>

@@02_reference_tables.sql
@@03_core_tables.sql
@@04_initiation_tables.sql
@@05_planning_tables.sql
@@06_execution_tables.sql
@@07_monitoring_closure_tables.sql
@@08_crosscutting_tables.sql
@@09_views.sql

PROMPT ============================================================
PROMPT  PMIS INSTALL - PL/SQL package SPECS (compiled first)
PROMPT ============================================================
@@10_pkg_pmis_util.pks
@@11_pkg_pmis_sec.pks
@@13_pkg_pmis_notify.pks
@@12_pkg_pmis_wf.pks
@@14_pkg_pmis_biz.pks

PROMPT ============================================================
PROMPT  PMIS INSTALL - PL/SQL package BODIES
PROMPT ============================================================
@@10_pkg_pmis_util.pkb
@@11_pkg_pmis_sec.pkb
@@13_pkg_pmis_notify.pkb
@@12_pkg_pmis_wf.pkb
@@14_pkg_pmis_biz.pkb

@@15_triggers.sql
@@16_jobs.sql
@@17_seed_data.sql

PROMPT ============================================================
PROMPT  PMIS INSTALL COMPLETE
PROMPT ============================================================
SELECT object_type, COUNT(*) AS cnt
  FROM user_objects
 GROUP BY object_type
 ORDER BY object_type;

SELECT object_name, status
  FROM user_objects
 WHERE status <> 'VALID'
 ORDER BY object_name;
