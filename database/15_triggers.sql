--------------------------------------------------------------------------------
-- 15_triggers.sql
-- Housekeeping triggers:
--   * audit-column maintenance (modified_by/modified_date) on key tables
--   * business-code auto-generation for risks / issues / CRs / deliverables
--   * risk score auto-recompute
--   * task-assignment & deliverable-acceptance notification hooks
--------------------------------------------------------------------------------
SET DEFINE OFF

--------------------------------------------------------------------------------
-- Generic modified-audit trigger factory (one per table; compact form).
--------------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER pmis_projects_biu
BEFORE INSERT OR UPDATE ON pmis_projects
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    :NEW.created_by   := NVL(:NEW.created_by, pmis_util.current_username);
    :NEW.created_date := NVL(:NEW.created_date, SYSTIMESTAMP);
  END IF;
  IF UPDATING THEN
    :NEW.modified_by   := pmis_util.current_username;
    :NEW.modified_date := SYSTIMESTAMP;
  END IF;
END;
/

--------------------------------------------------------------------------------
-- RISKS : auto risk_code + recompute score on prob/impact change.
--------------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER pmis_risks_biu
BEFORE INSERT OR UPDATE ON pmis_risks
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    IF :NEW.risk_code IS NULL THEN
      :NEW.risk_code := pmis_util.next_code('RISK', :NEW.project_id, 'R-', 3);
    END IF;
    :NEW.created_by := NVL(:NEW.created_by, pmis_util.current_username);
  ELSE
    :NEW.modified_by   := pmis_util.current_username;
    :NEW.modified_date := SYSTIMESTAMP;
  END IF;

  -- Derive score/priority from reference weights (kept in-row for fast reporting).
  :NEW.risk_score := NVL(pmis_util.ref_weight('PROBABILITY', :NEW.probability),0)
                   * NVL(pmis_util.ref_weight('IMPACT_LEVEL', :NEW.impact),0);
  :NEW.risk_priority := CASE WHEN :NEW.risk_score >= 15 THEN 'HIGH'
                            WHEN :NEW.risk_score >= 6  THEN 'MED'
                            ELSE 'LOW' END;
END;
/

--------------------------------------------------------------------------------
-- ISSUES : auto issue_code.
--------------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER pmis_issues_biu
BEFORE INSERT OR UPDATE ON pmis_issues
FOR EACH ROW
BEGIN
  IF INSERTING AND :NEW.issue_code IS NULL THEN
    :NEW.issue_code := pmis_util.next_code('ISSUE', :NEW.project_id, 'ISS-', 3);
  END IF;
  IF UPDATING THEN
    :NEW.modified_by := pmis_util.current_username;
    :NEW.modified_date := SYSTIMESTAMP;
  END IF;
END;
/

--------------------------------------------------------------------------------
-- CHANGE REQUESTS : auto cr_code.
--------------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER pmis_cr_biu
BEFORE INSERT OR UPDATE ON pmis_change_requests
FOR EACH ROW
BEGIN
  IF INSERTING AND :NEW.cr_code IS NULL THEN
    :NEW.cr_code := pmis_util.next_code('CR', :NEW.project_id, 'CR-', 3);
  END IF;
  IF UPDATING THEN
    :NEW.modified_by := pmis_util.current_username;
    :NEW.modified_date := SYSTIMESTAMP;
  END IF;
END;
/

--------------------------------------------------------------------------------
-- DELIVERABLES : auto deliverable_code + acceptance notification.
--------------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER pmis_deliv_biu
BEFORE INSERT OR UPDATE ON pmis_deliverables
FOR EACH ROW
BEGIN
  IF INSERTING AND :NEW.deliverable_code IS NULL THEN
    :NEW.deliverable_code := pmis_util.next_code('DELIV', :NEW.project_id, 'DLV-', 3);
  END IF;
  IF UPDATING THEN
    :NEW.modified_by := pmis_util.current_username;
    :NEW.modified_date := SYSTIMESTAMP;
    IF :NEW.status = 'COMPLETED' AND NVL(:OLD.status,'X') <> 'COMPLETED'
       AND :NEW.completion_date IS NULL THEN
      :NEW.completion_date := SYSDATE;
    END IF;
  END IF;
END;
/

CREATE OR REPLACE TRIGGER pmis_deliv_air
AFTER UPDATE OF status ON pmis_deliverables
FOR EACH ROW
WHEN (NEW.status IN ('DELIVERED','ACCEPTED','REJECTED'))
DECLARE
  v_approver NUMBER;
BEGIN
  IF :NEW.status = 'DELIVERED' THEN
    -- Notify the indenting-department acceptor (project approver fallback).
    SELECT NVL(approver_user_id, pm_user_id) INTO v_approver
      FROM pmis_projects WHERE project_id = :NEW.project_id;
    pmis_notify.enqueue(v_approver, 'APPROVAL_REQ',
      'Deliverable ready for acceptance: ' || :NEW.deliverable_code,
      'Deliverable "' || :NEW.deliverable_name || '" is ready for your review/acceptance.',
      :NEW.project_id, 'DELIVERABLE', :NEW.deliverable_id, NULL, 'BOTH', 'HIGH');
  ELSIF :NEW.status IN ('ACCEPTED','REJECTED') THEN
    pmis_notify.enqueue(:NEW.owner_user_id, 'INFO',
      'Deliverable ' || :NEW.status || ': ' || :NEW.deliverable_code,
      'Deliverable "' || :NEW.deliverable_name || '" was ' || :NEW.status || '.',
      :NEW.project_id, 'DELIVERABLE', :NEW.deliverable_id);
  END IF;
END;
/

--------------------------------------------------------------------------------
-- TASK RESOURCES : notify assignee when a task is assigned to them.
--------------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER pmis_taskres_air
AFTER INSERT ON pmis_task_resources
FOR EACH ROW
WHEN (NEW.user_id IS NOT NULL)
DECLARE
  v_task pmis_tasks%ROWTYPE;
BEGIN
  SELECT * INTO v_task FROM pmis_tasks WHERE task_id = :NEW.task_id;
  pmis_notify.enqueue(:NEW.user_id, 'INFO',
    'Task assigned: ' || v_task.task_name,
    'Task "' || v_task.task_name || '" has been assigned to you'
    || CASE WHEN v_task.planned_finish IS NOT NULL
            THEN ', due ' || TO_CHAR(v_task.planned_finish,'DD-Mon-YYYY') || '.'
            ELSE '.' END,
    v_task.project_id, 'TASK', v_task.task_id);
END;
/

--------------------------------------------------------------------------------
-- MEETING ACTIONS : notify responsible person on new open action item.
--------------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER pmis_mtg_act_air
AFTER INSERT ON pmis_meeting_actions
FOR EACH ROW
WHEN (NEW.responsible_id IS NOT NULL)
BEGIN
  pmis_notify.enqueue(:NEW.responsible_id, 'INFO',
    'New action item assigned',
    'Action: ' || :NEW.action_desc
    || CASE WHEN :NEW.due_date IS NOT NULL
            THEN ' (due ' || TO_CHAR(:NEW.due_date,'DD-Mon-YYYY') || ')' ELSE '' END,
    :NEW.project_id, 'MEETING_ACTION', :NEW.action_id);
END;
/

--------------------------------------------------------------------------------
-- ISSUES : notify PM + owner on new issue (esp. high priority).
--------------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER pmis_issues_air
AFTER INSERT ON pmis_issues
FOR EACH ROW
DECLARE
  v_pm NUMBER;
BEGIN
  SELECT pm_user_id INTO v_pm FROM pmis_projects WHERE project_id = :NEW.project_id;
  IF v_pm IS NOT NULL AND v_pm <> NVL(:NEW.raised_by_id,-1) THEN
    pmis_notify.enqueue(v_pm, CASE WHEN :NEW.priority='HIGH' THEN 'ESCALATION' ELSE 'INFO' END,
      'New issue logged: ' || :NEW.issue_code,
      'A new ' || NVL(:NEW.priority,'') || ' priority issue was logged.',
      :NEW.project_id, 'ISSUE', :NEW.issue_id, NULL, 'BOTH',
      CASE WHEN :NEW.priority='HIGH' THEN 'HIGH' ELSE 'NORMAL' END);
  END IF;
  IF :NEW.issue_owner_id IS NOT NULL AND :NEW.issue_owner_id <> NVL(v_pm,-1) THEN
    pmis_notify.enqueue(:NEW.issue_owner_id, 'INFO',
      'Issue assigned to you: ' || :NEW.issue_code,
      'You have been assigned to resolve issue ' || :NEW.issue_code || '.',
      :NEW.project_id, 'ISSUE', :NEW.issue_id);
  END IF;
END;
/
