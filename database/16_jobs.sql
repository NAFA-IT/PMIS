--------------------------------------------------------------------------------
-- 16_jobs.sql
-- DBMS_SCHEDULER jobs that drive automation.
--
-- APEX_MAIL and pmis_util (which reads APEX$SESSION context) require an APEX
-- session. Scheduler jobs have no APEX session by default, so each job body
-- establishes one with apex_session.create_session before doing work and
-- detaches afterwards.
--
-- IMPORTANT: set PMIS_APP_ID below to the application id you assigned when you
-- imported the APEX app (Shared Components > Application Definition). Run this
-- script AFTER importing the application. It is intentionally the last DB step.
--------------------------------------------------------------------------------
SET DEFINE ON
DEFINE PMIS_APP_ID = 100

-- Stored procedure wrappers give the scheduler a stable, session-aware entry point.
CREATE OR REPLACE PROCEDURE pmis_job_send_mail AS
BEGIN
  -- Attach an APEX session so APEX_MAIL and APP_USER context resolve.
  APEX_SESSION.CREATE_SESSION(p_app_id   => &PMIS_APP_ID.,
                              p_page_id  => 1,
                              p_username => 'PMIS_SCHEDULER');
  pmis_notify.send_pending(p_batch_limit => 200);
  APEX_SESSION.DELETE_SESSION;
EXCEPTION
  WHEN OTHERS THEN
    BEGIN APEX_SESSION.DELETE_SESSION; EXCEPTION WHEN OTHERS THEN NULL; END;
    -- Never let the queue processor die silently: log and continue next run.
    INSERT INTO pmis_audit_trail (entity_type, action_type, new_value)
    VALUES ('JOB','ERROR','send_mail: ' || SUBSTR(SQLERRM,1,2000));
    COMMIT;
END;
/

CREATE OR REPLACE PROCEDURE pmis_job_escalations AS
BEGIN
  APEX_SESSION.CREATE_SESSION(p_app_id   => &PMIS_APP_ID.,
                              p_page_id  => 1,
                              p_username => 'PMIS_SCHEDULER');
  pmis_notify.process_escalations;
  -- Nightly project health roll-up for all active projects.
  FOR p IN (SELECT project_id FROM pmis_projects WHERE status = 'ACTIVE') LOOP
    pmis_biz.recompute_project(p.project_id);
  END LOOP;
  COMMIT;
  APEX_SESSION.DELETE_SESSION;
EXCEPTION
  WHEN OTHERS THEN
    BEGIN APEX_SESSION.DELETE_SESSION; EXCEPTION WHEN OTHERS THEN NULL; END;
    INSERT INTO pmis_audit_trail (entity_type, action_type, new_value)
    VALUES ('JOB','ERROR','escalations: ' || SUBSTR(SQLERRM,1,2000));
    COMMIT;
END;
/

-- (Re)create the jobs. Wrapped in a block so re-runs are idempotent.
BEGIN
  BEGIN DBMS_SCHEDULER.DROP_JOB('PMIS_MAIL_JOB', TRUE); EXCEPTION WHEN OTHERS THEN NULL; END;
  BEGIN DBMS_SCHEDULER.DROP_JOB('PMIS_ESCALATION_JOB', TRUE); EXCEPTION WHEN OTHERS THEN NULL; END;

  -- Flush the notification queue every 5 minutes.
  DBMS_SCHEDULER.CREATE_JOB(
    job_name        => 'PMIS_MAIL_JOB',
    job_type        => 'STORED_PROCEDURE',
    job_action      => 'PMIS_JOB_SEND_MAIL',
    start_date      => SYSTIMESTAMP,
    repeat_interval => 'FREQ=MINUTELY;INTERVAL=5',
    enabled         => TRUE,
    comments        => 'PMIS: flush queued email notifications via APEX_MAIL');

  -- Process reminders/escalations + health roll-up daily at 07:00.
  DBMS_SCHEDULER.CREATE_JOB(
    job_name        => 'PMIS_ESCALATION_JOB',
    job_type        => 'STORED_PROCEDURE',
    job_action      => 'PMIS_JOB_ESCALATIONS',
    start_date      => TRUNC(SYSDATE)+1+7/24,
    repeat_interval => 'FREQ=DAILY;BYHOUR=7;BYMINUTE=0',
    enabled         => TRUE,
    comments        => 'PMIS: TAT reminders, escalations, and nightly health roll-up');
END;
/

PROMPT PMIS scheduler jobs created (PMIS_MAIL_JOB, PMIS_ESCALATION_JOB).
