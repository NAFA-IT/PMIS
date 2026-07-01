--------------------------------------------------------------------------------
-- 09_views.sql
-- Reporting / dashboard views. These centralise the query logic used by APEX
-- report regions, charts, and dashboards so pages stay thin.
--------------------------------------------------------------------------------
SET DEFINE OFF

--------------------------------------------------------------------------------
-- VW_PROJECT_SUMMARY : one row per project with rolled-up health metrics
--------------------------------------------------------------------------------
CREATE OR REPLACE VIEW pmis_vw_project_summary AS
SELECT p.project_id,
       p.project_code,
       p.project_name,
       p.project_type,
       p.lifecycle_status,
       p.status,
       p.overall_rag,
       p.planned_start,
       p.planned_finish,
       p.actual_start,
       p.actual_finish,
       p.estimated_budget,
       sd.dept_name              AS sponsor_dept,
       idp.dept_name             AS indenting_dept,
       pm.full_name              AS project_manager,
       ap.full_name              AS approver,
       NVL(p.percent_complete,0) AS percent_complete,
       (SELECT COUNT(*) FROM pmis_tasks t
         WHERE t.project_id = p.project_id)                              AS task_count,
       (SELECT COUNT(*) FROM pmis_tasks t
         WHERE t.project_id = p.project_id
           AND t.status = 'COMPLETE')                                    AS tasks_complete,
       (SELECT COUNT(*) FROM pmis_tasks t
         WHERE t.project_id = p.project_id
           AND t.status <> 'COMPLETE'
           AND t.planned_finish < TRUNC(SYSDATE))                        AS tasks_overdue,
       (SELECT COUNT(*) FROM pmis_risks r
         WHERE r.project_id = p.project_id AND r.status <> 'CLOSED')     AS open_risks,
       (SELECT COUNT(*) FROM pmis_risks r
         WHERE r.project_id = p.project_id AND r.status <> 'CLOSED'
           AND r.risk_priority = 'HIGH')                                 AS high_risks,
       (SELECT COUNT(*) FROM pmis_issues i
         WHERE i.project_id = p.project_id
           AND i.status NOT IN ('RESOLVED','CLOSED'))                    AS open_issues,
       (SELECT COUNT(*) FROM pmis_issues i
         WHERE i.project_id = p.project_id
           AND i.status NOT IN ('RESOLVED','CLOSED')
           AND i.priority = 'HIGH')                                      AS high_issues,
       (SELECT COUNT(*) FROM pmis_deliverables d
         WHERE d.project_id = p.project_id)                             AS deliverables_total,
       (SELECT COUNT(*) FROM pmis_deliverables d
         WHERE d.project_id = p.project_id AND d.status = 'ACCEPTED')   AS deliverables_accepted,
       (SELECT NVL(SUM(bl.planned_cost),0) FROM pmis_budget_lines bl
         WHERE bl.project_id = p.project_id)                            AS budget_planned,
       (SELECT NVL(SUM(bl.actual_cost),0) FROM pmis_budget_lines bl
         WHERE bl.project_id = p.project_id)                            AS budget_actual
  FROM pmis_projects p
  LEFT JOIN pmis_departments sd  ON sd.dept_id  = p.sponsor_dept_id
  LEFT JOIN pmis_departments idp ON idp.dept_id = p.indenting_dept_id
  LEFT JOIN pmis_users pm         ON pm.user_id  = p.pm_user_id
  LEFT JOIN pmis_users ap         ON ap.user_id  = p.approver_user_id;

--------------------------------------------------------------------------------
-- VW_MY_APPROVALS : pending approvals addressed to the current APEX user
--------------------------------------------------------------------------------
CREATE OR REPLACE VIEW pmis_vw_my_approvals AS
SELECT a.approval_id,
       a.project_id,
       p.project_code,
       p.project_name,
       a.entity_type,
       a.entity_id,
       a.step_no,
       a.approver_id,
       u.username        AS approver_username,
       a.due_date,
       a.reminder_count,
       a.escalated_yn,
       a.created_date,
       CASE WHEN a.due_date < TRUNC(SYSDATE) THEN 'OVERDUE'
            WHEN a.due_date = TRUNC(SYSDATE) THEN 'DUE_TODAY'
            ELSE 'ON_TIME' END AS due_state
  FROM pmis_approvals a
  JOIN pmis_projects p ON p.project_id = a.project_id
  JOIN pmis_users    u ON u.user_id    = a.approver_id
 WHERE a.action = 'PENDING';

--------------------------------------------------------------------------------
-- VW_MY_TASKS : task inbox across all projects for a user
--------------------------------------------------------------------------------
CREATE OR REPLACE VIEW pmis_vw_my_tasks AS
SELECT t.task_id,
       t.project_id,
       p.project_code,
       p.project_name,
       t.task_code,
       t.task_name,
       t.owner_user_id,
       u.username         AS owner_username,
       t.planned_start,
       t.planned_finish,
       t.percent_complete,
       t.status,
       CASE WHEN t.status <> 'COMPLETE' AND t.planned_finish < TRUNC(SYSDATE)
            THEN 'OVERDUE' ELSE 'OK' END AS overdue_flag
  FROM pmis_tasks t
  JOIN pmis_projects p ON p.project_id = t.project_id
  LEFT JOIN pmis_users u ON u.user_id = t.owner_user_id;

--------------------------------------------------------------------------------
-- VW_MY_NOTIFICATIONS : in-app inbox for the current user
--------------------------------------------------------------------------------
CREATE OR REPLACE VIEW pmis_vw_my_notifications AS
SELECT n.notification_id,
       n.recipient_id,
       u.username AS recipient_username,
       n.project_id,
       n.notif_type,
       n.subject,
       n.body,
       n.deep_link,
       n.priority,
       n.is_read,
       n.queued_date
  FROM pmis_notifications n
  JOIN pmis_users u ON u.user_id = n.recipient_id
 WHERE n.channel IN ('INAPP','BOTH');

--------------------------------------------------------------------------------
-- VW_WBS_TREE : WBS hierarchy with level & path for tree/APEX tree region
--------------------------------------------------------------------------------
CREATE OR REPLACE VIEW pmis_vw_wbs_tree AS
SELECT w.wbs_id,
       w.project_id,
       w.parent_wbs_id,
       w.wbs_code,
       w.wbs_name,
       w.is_deliverable,
       w.owner_user_id,
       LEVEL AS tree_level,
       SYS_CONNECT_BY_PATH(w.wbs_name, ' / ') AS wbs_path
  FROM pmis_wbs w
 START WITH w.parent_wbs_id IS NULL
CONNECT BY PRIOR w.wbs_id = w.parent_wbs_id;

--------------------------------------------------------------------------------
-- VW_GANTT : task rows shaped for the JS Gantt component
--------------------------------------------------------------------------------
CREATE OR REPLACE VIEW pmis_vw_gantt AS
SELECT t.task_id,
       t.project_id,
       t.parent_task_id,
       t.task_name,
       t.is_milestone,
       t.is_summary,
       t.planned_start,
       t.planned_finish,
       t.baseline_start,
       t.baseline_finish,
       t.actual_start,
       t.actual_finish,
       t.percent_complete,
       t.status,
       u.full_name AS owner_name,
       (SELECT LISTAGG(d.predecessor_id, ',') WITHIN GROUP (ORDER BY d.predecessor_id)
          FROM pmis_task_dependencies d
         WHERE d.successor_id = t.task_id) AS predecessors
  FROM pmis_tasks t
  LEFT JOIN pmis_users u ON u.user_id = t.owner_user_id;
