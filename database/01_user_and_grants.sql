--------------------------------------------------------------------------------
-- 01_user_and_grants.sql
-- Creates the PMIS schema owner and grants the privileges required by an
-- APEX-hosted application on Oracle 19c. Run this AS a DBA / SYS in the PDB.
--
-- Best practice:
--   * The PMIS schema OWNS the data objects (tables, packages).
--   * The APEX application's parsing schema = PMIS.
--   * End users authenticate through APEX (SSO/AD) - they do NOT get DB accounts.
--------------------------------------------------------------------------------
SET DEFINE OFF

-- Drop-if-exists guard (safe re-run). Comment out for a first-time controlled install.
DECLARE
  v_cnt INTEGER;
BEGIN
  SELECT COUNT(*) INTO v_cnt FROM dba_users WHERE username = 'PMIS';
  IF v_cnt > 0 THEN
    EXECUTE IMMEDIATE 'DROP USER PMIS CASCADE';
    DBMS_OUTPUT.PUT_LINE('Existing PMIS user dropped.');
  END IF;
END;
/

CREATE USER PMIS IDENTIFIED BY "Ch@ngeMe_2026"
  DEFAULT TABLESPACE USERS
  TEMPORARY TABLESPACE TEMP
  QUOTA UNLIMITED ON USERS;

-- Connectivity / object creation
GRANT CREATE SESSION           TO PMIS;
GRANT CREATE TABLE             TO PMIS;
GRANT CREATE VIEW              TO PMIS;
GRANT CREATE SEQUENCE          TO PMIS;
GRANT CREATE PROCEDURE         TO PMIS;   -- packages, procedures, functions
GRANT CREATE TRIGGER           TO PMIS;
GRANT CREATE TYPE              TO PMIS;
GRANT CREATE SYNONYM           TO PMIS;
GRANT CREATE JOB               TO PMIS;   -- DBMS_SCHEDULER jobs
GRANT CREATE MATERIALIZED VIEW TO PMIS;

-- Supplied packages used by the application
GRANT EXECUTE ON DBMS_CRYPTO     TO PMIS;   -- optional hashing helpers
GRANT EXECUTE ON DBMS_SCHEDULER  TO PMIS;
GRANT EXECUTE ON DBMS_LOB        TO PMIS;
GRANT EXECUTE ON UTL_MAIL        TO PMIS;   -- optional; APEX_MAIL is primary channel

-- APEX mail / utilities are granted to the parsing schema automatically when the
-- workspace is assigned. If running APEX_MAIL from a scheduler job outside an
-- APEX session, ensure ACLs allow the schema (configured by DBA in APEX admin).

PROMPT PMIS user created. CHANGE THE PASSWORD before production use.
