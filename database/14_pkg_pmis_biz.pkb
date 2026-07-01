--------------------------------------------------------------------------------
-- PMIS_BIZ body
--------------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY pmis_biz AS

  PROCEDURE create_project (p_project_name   IN VARCHAR2,
                            p_project_type   IN VARCHAR2,
                            p_sponsor_dept   IN NUMBER,
                            p_indenting_dept IN NUMBER,
                            p_pm_user_id     IN NUMBER,
                            p_approver_id    IN NUMBER,
                            p_est_budget     IN NUMBER   DEFAULT NULL,
                            p_planned_start  IN DATE     DEFAULT NULL,
                            p_planned_finish IN DATE     DEFAULT NULL,
                            p_scorecard_ref  IN VARCHAR2 DEFAULT NULL,
                            p_template_code  IN VARCHAR2 DEFAULT NULL,
                            o_project_id     OUT NUMBER,
                            o_charter_id     OUT NUMBER) IS
    v_code VARCHAR2(30) := pmis_util.next_project_code;
  BEGIN
    INSERT INTO pmis_projects
      (project_code, project_name, project_type, sponsor_dept_id, indenting_dept_id,
       pm_user_id, approver_user_id, estimated_budget, planned_start, planned_finish,
       scorecard_ref, template_code, lifecycle_status, status)
    VALUES
      (v_code, p_project_name, p_project_type, p_sponsor_dept, p_indenting_dept,
       p_pm_user_id, p_approver_id, p_est_budget, p_planned_start, p_planned_finish,
       p_scorecard_ref, p_template_code, 'INITIATION', 'DRAFT')
    RETURNING project_id INTO o_project_id;

    -- Seed the charter (1:1) with basic info carried from the project.
    INSERT INTO pmis_charters
      (project_id, charter_code, timeline_start, timeline_finish, estimated_budget, status)
    VALUES
      (o_project_id, 'CH-' || v_code, p_planned_start, p_planned_finish, p_est_budget, 'DRAFT')
    RETURNING charter_id INTO o_charter_id;

    -- Register PM + approver as project members.
    INSERT INTO pmis_project_members (project_id, user_id, project_role)
    VALUES (o_project_id, p_pm_user_id, 'PM');
    IF p_approver_id IS NOT NULL THEN
      INSERT INTO pmis_project_members (project_id, user_id, project_role)
      VALUES (o_project_id, p_approver_id, 'APPROVER');
    END IF;

    pmis_util.log_audit(o_project_id, 'PROJECT', o_project_id, 'INSERT');
    pmis_util.log_activity(o_project_id, 'CREATE',
        'Project ' || v_code || ' created', 'PROJECT', o_project_id);
  END create_project;

  --------------------------------------------------------------------------
  PROCEDURE recompute_risk (p_risk_id IN NUMBER) IS
    v_prob NUMBER;
    v_imp  NUMBER;
    v_score NUMBER;
    v_prio VARCHAR2(20);
    v_prob_code pmis_risks.probability%TYPE;
    v_imp_code  pmis_risks.impact%TYPE;
  BEGIN
    SELECT probability, impact INTO v_prob_code, v_imp_code
      FROM pmis_risks WHERE risk_id = p_risk_id;

    v_prob := NVL(pmis_util.ref_weight('PROBABILITY', v_prob_code), 0);
    v_imp  := NVL(pmis_util.ref_weight('IMPACT_LEVEL', v_imp_code), 0);
    v_score := v_prob * v_imp;

    -- 5x5 style matrix: HIGH >= 15, MED >= 6, else LOW.
    v_prio := CASE WHEN v_score >= 15 THEN 'HIGH'
                   WHEN v_score >= 6  THEN 'MED'
                   ELSE 'LOW' END;

    UPDATE pmis_risks
       SET risk_score = v_score, risk_priority = v_prio
     WHERE risk_id = p_risk_id;
  END recompute_risk;

  --------------------------------------------------------------------------
  PROCEDURE risk_to_issue (p_risk_id IN NUMBER, o_issue_id OUT NUMBER) IS
    v_risk pmis_risks%ROWTYPE;
    v_code VARCHAR2(20);
  BEGIN
    SELECT * INTO v_risk FROM pmis_risks WHERE risk_id = p_risk_id;
    v_code := pmis_util.next_code('ISSUE', v_risk.project_id, 'ISS-', 3);

    INSERT INTO pmis_issues
      (project_id, issue_code, issue_desc, date_identified, raised_by_id,
       issue_type, priority, impact_desc, issue_owner_id, status, linked_risk_id)
    VALUES
      (v_risk.project_id, v_code,
       'Risk materialised: ' || DBMS_LOB.SUBSTR(v_risk.risk_description,3000,1),
       SYSDATE, pmis_util.current_user_id, v_risk.risk_category,
       v_risk.risk_priority, 'Auto-created from occurred risk ' || v_risk.risk_code,
       v_risk.risk_owner_id, 'OPEN', p_risk_id)
    RETURNING issue_id INTO o_issue_id;

    UPDATE pmis_risks
       SET status = 'OCCURRED', linked_issue_id = o_issue_id
     WHERE risk_id = p_risk_id;

    pmis_notify.enqueue_project(v_risk.project_id, 'ESCALATION',
      'Risk occurred -> Issue ' || v_code,
      'Risk ' || v_risk.risk_code || ' has occurred and been logged as issue '
      || v_code || '. Immediate attention required.',
      'PM', 'ISSUE', o_issue_id);

    pmis_util.log_activity(v_risk.project_id, 'RISK_OCCURRED',
      'Risk ' || v_risk.risk_code || ' converted to issue ' || v_code,
      'ISSUE', o_issue_id);
  END risk_to_issue;

  --------------------------------------------------------------------------
  PROCEDURE recompute_project (p_project_id IN NUMBER) IS
    v_pct   NUMBER;
    v_over  NUMBER;
    v_high_iss NUMBER;
    v_budget_over NUMBER;
    v_rag   VARCHAR2(10);
    v_bud_plan NUMBER;
    v_bud_act  NUMBER;
  BEGIN
    -- % complete = average of leaf task % complete (weighted by duration if present).
    SELECT ROUND(NVL(SUM(NVL(duration_days,1) * NVL(percent_complete,0))
                     / NULLIF(SUM(NVL(duration_days,1)),0), 2), 2)
      INTO v_pct
      FROM pmis_tasks
     WHERE project_id = p_project_id
       AND is_summary = 'N';

    SELECT COUNT(*) INTO v_over
      FROM pmis_tasks
     WHERE project_id = p_project_id
       AND status <> 'COMPLETE'
       AND planned_finish < TRUNC(SYSDATE);

    SELECT COUNT(*) INTO v_high_iss
      FROM pmis_issues
     WHERE project_id = p_project_id
       AND status NOT IN ('RESOLVED','CLOSED')
       AND priority = 'HIGH';

    SELECT NVL(SUM(planned_cost),0), NVL(SUM(actual_cost),0)
      INTO v_bud_plan, v_bud_act
      FROM pmis_budget_lines WHERE project_id = p_project_id;

    v_budget_over := CASE WHEN v_bud_plan > 0 AND v_bud_act > v_bud_plan * 1.10
                          THEN 1 ELSE 0 END;

    -- RAG: RED if high issues or many overdue or >10% over budget;
    --      AMBER if some overdue tasks; else GREEN.
    v_rag := CASE
               WHEN v_high_iss > 0 OR v_over >= 5 OR v_budget_over = 1 THEN 'RED'
               WHEN v_over > 0 THEN 'AMBER'
               ELSE 'GREEN'
             END;

    UPDATE pmis_projects
       SET percent_complete = NVL(v_pct,0),
           overall_rag      = v_rag,
           modified_by      = pmis_util.current_username,
           modified_date    = SYSTIMESTAMP
     WHERE project_id = p_project_id;
  END recompute_project;

  --------------------------------------------------------------------------
  PROCEDURE seed_deliverables_from_scope (p_project_id IN NUMBER, p_scope_id IN NUMBER) IS
  BEGIN
    -- Create a deliverable for each WBS node flagged as a deliverable that does
    -- not yet have a matching register entry.
    FOR w IN (SELECT wbs_id, wbs_name, owner_user_id
                FROM pmis_wbs
               WHERE project_id = p_project_id
                 AND is_deliverable = 'Y'
                 AND wbs_id NOT IN (SELECT NVL(wbs_id,-1) FROM pmis_deliverables
                                     WHERE project_id = p_project_id)) LOOP
      INSERT INTO pmis_deliverables
        (project_id, deliverable_code, deliverable_name, wbs_id, scope_id,
         owner_user_id, status)
      VALUES
        (p_project_id, pmis_util.next_code('DELIV', p_project_id, 'DLV-', 3),
         w.wbs_name, w.wbs_id, p_scope_id, w.owner_user_id, 'NOT_STARTED');
    END LOOP;
    pmis_util.log_activity(p_project_id, 'SEED_DELIVERABLES',
      'Deliverables register seeded from scope/WBS', 'SCOPE', p_scope_id);
  END seed_deliverables_from_scope;

  --------------------------------------------------------------------------
  FUNCTION next_wbs_code (p_project_id IN NUMBER, p_parent_wbs_id IN NUMBER) RETURN VARCHAR2 IS
    v_parent_code pmis_wbs.wbs_code%TYPE;
    v_next NUMBER;
  BEGIN
    IF p_parent_wbs_id IS NULL THEN
      SELECT NVL(MAX(TO_NUMBER(REGEXP_SUBSTR(wbs_code,'^\d+'))),0) + 1
        INTO v_next
        FROM pmis_wbs
       WHERE project_id = p_project_id AND parent_wbs_id IS NULL
         AND REGEXP_LIKE(wbs_code,'^\d+$');
      RETURN TO_CHAR(v_next);
    ELSE
      SELECT wbs_code INTO v_parent_code FROM pmis_wbs WHERE wbs_id = p_parent_wbs_id;
      SELECT NVL(MAX(TO_NUMBER(REGEXP_SUBSTR(wbs_code,'[^.]+$'))),0) + 1
        INTO v_next
        FROM pmis_wbs
       WHERE parent_wbs_id = p_parent_wbs_id
         AND REGEXP_LIKE(wbs_code, '^' || v_parent_code || '\.\d+$');
      RETURN v_parent_code || '.' || TO_CHAR(v_next);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    RETURN NVL(v_parent_code || '.', '') || '1';
  END next_wbs_code;

  --------------------------------------------------------------------------
  PROCEDURE generate_status_report (p_project_id IN NUMBER,
                                    p_period_from IN DATE,
                                    p_period_to   IN DATE,
                                    o_status_report_id OUT NUMBER) IS
    v_pct_act NUMBER;
    v_pct_pln NUMBER;
    v_bud_pln NUMBER;
    v_bud_act NUMBER;
    v_rag     VARCHAR2(10);
  BEGIN
    recompute_project(p_project_id);

    SELECT percent_complete, overall_rag INTO v_pct_act, v_rag
      FROM pmis_projects WHERE project_id = p_project_id;

    -- Planned % = elapsed schedule fraction between planned start/finish.
    SELECT CASE WHEN planned_finish > planned_start
                THEN LEAST(100, GREATEST(0,
                     ROUND((p_period_to - planned_start)
                           / NULLIF(planned_finish - planned_start,0) * 100, 2)))
                ELSE NULL END
      INTO v_pct_pln
      FROM pmis_projects WHERE project_id = p_project_id;

    SELECT NVL(SUM(planned_cost),0), NVL(SUM(actual_cost),0)
      INTO v_bud_pln, v_bud_act
      FROM pmis_budget_lines WHERE project_id = p_project_id;

    INSERT INTO pmis_status_reports
      (project_id, report_code, period_from, period_to, overall_rag,
       pct_complete_actual, pct_complete_plan, budget_spent, budget_total,
       schedule_status, budget_status, status)
    VALUES
      (p_project_id,
       pmis_util.next_code('STATUS', p_project_id, 'SR-', 3),
       p_period_from, p_period_to, v_rag,
       v_pct_act, v_pct_pln, v_bud_act, v_bud_pln,
       'Actual ' || NVL(v_pct_act,0) || '% vs planned ' || NVL(v_pct_pln,0) || '%.',
       'Spent ' || v_bud_act || ' of ' || v_bud_pln
        || CASE WHEN v_bud_pln > 0
                THEN ' (' || ROUND(v_bud_act/v_bud_pln*100,1) || '%).' ELSE '.' END,
       'DRAFT')
    RETURNING status_report_id INTO o_status_report_id;

    pmis_util.log_activity(p_project_id, 'STATUS_REPORT',
      'Status report generated for period ending ' || TO_CHAR(p_period_to,'DD-Mon-YYYY'),
      'STATUS_REPORT', o_status_report_id);
  END generate_status_report;

  --------------------------------------------------------------------------
  PROCEDURE generate_performance_report (p_project_id IN NUMBER,
                                        p_as_of_date IN DATE,
                                        o_perf_report_id OUT NUMBER) IS
    v_pct_act NUMBER; v_pct_pln NUMBER;
    v_bud_pln NUMBER; v_bud_act NUMBER; v_ev NUMBER;
    v_spi NUMBER; v_cpi NUMBER; v_sv NUMBER; v_cv NUMBER;
    v_deliv_tot NUMBER; v_deliv_acc NUMBER;
    v_open_risk NUMBER; v_high_risk NUMBER; v_open_iss NUMBER; v_high_iss NUMBER;
    v_rag VARCHAR2(10);
  BEGIN
    recompute_project(p_project_id);
    SELECT percent_complete, overall_rag INTO v_pct_act, v_rag
      FROM pmis_projects WHERE project_id = p_project_id;

    SELECT CASE WHEN planned_finish > planned_start
                THEN LEAST(100, GREATEST(0,
                     ROUND((p_as_of_date - planned_start)
                           / NULLIF(planned_finish - planned_start,0) * 100, 2)))
                ELSE NULL END
      INTO v_pct_pln
      FROM pmis_projects WHERE project_id = p_project_id;

    SELECT NVL(SUM(planned_cost),0), NVL(SUM(actual_cost),0)
      INTO v_bud_pln, v_bud_act
      FROM pmis_budget_lines WHERE project_id = p_project_id;

    -- Simplified EVM: EV = %complete * BAC ; PV = planned% * BAC.
    v_ev  := NVL(v_pct_act,0)/100 * v_bud_pln;
    v_sv  := v_ev - (NVL(v_pct_pln,0)/100 * v_bud_pln);
    v_cv  := v_ev - v_bud_act;
    v_spi := CASE WHEN v_pct_pln > 0 THEN ROUND(v_pct_act / v_pct_pln, 3) END;
    v_cpi := CASE WHEN v_bud_act > 0 THEN ROUND(v_ev / v_bud_act, 3) END;

    SELECT COUNT(*), SUM(CASE WHEN status='ACCEPTED' THEN 1 ELSE 0 END)
      INTO v_deliv_tot, v_deliv_acc
      FROM pmis_deliverables WHERE project_id = p_project_id;

    SELECT SUM(CASE WHEN status<>'CLOSED' THEN 1 ELSE 0 END),
           SUM(CASE WHEN status<>'CLOSED' AND risk_priority='HIGH' THEN 1 ELSE 0 END)
      INTO v_open_risk, v_high_risk
      FROM pmis_risks WHERE project_id = p_project_id;

    SELECT SUM(CASE WHEN status NOT IN ('RESOLVED','CLOSED') THEN 1 ELSE 0 END),
           SUM(CASE WHEN status NOT IN ('RESOLVED','CLOSED') AND priority='HIGH' THEN 1 ELSE 0 END)
      INTO v_open_iss, v_high_iss
      FROM pmis_issues WHERE project_id = p_project_id;

    INSERT INTO pmis_performance_reports
      (project_id, report_code, as_of_date, pct_complete_plan, pct_complete_actual,
       spi, sv_amount, budget_total, actual_cost, earned_value, cpi, cv_amount,
       deliv_total, deliv_accepted, open_risks, high_risks, open_issues, high_issues,
       overall_rag, status)
    VALUES
      (p_project_id, pmis_util.next_code('PERF', p_project_id, 'PR-', 3), p_as_of_date,
       v_pct_pln, v_pct_act, v_spi, v_sv, v_bud_pln, v_bud_act, v_ev, v_cpi, v_cv,
       NVL(v_deliv_tot,0), NVL(v_deliv_acc,0), NVL(v_open_risk,0), NVL(v_high_risk,0),
       NVL(v_open_iss,0), NVL(v_high_iss,0), v_rag, 'DRAFT')
    RETURNING perf_report_id INTO o_perf_report_id;

    pmis_util.log_activity(p_project_id, 'PERF_REPORT',
      'Performance report generated as of ' || TO_CHAR(p_as_of_date,'DD-Mon-YYYY'),
      'PERF_REPORT', o_perf_report_id);
  END generate_performance_report;

  --------------------------------------------------------------------------
  PROCEDURE populate_closure_report (p_project_id IN NUMBER, o_closure_id OUT NUMBER) IS
    v_overview  CLOB;
    v_deliv     CLOB;
    v_sched     CLOB;
    v_cost      CLOB;
    v_risk      CLOB;
    v_exists    NUMBER;
    v_pln NUMBER; v_act NUMBER;
  BEGIN
    -- Overview from charter/project.
    SELECT 'Project: ' || p.project_code || ' - ' || p.project_name || CHR(10) ||
           'Type: ' || NVL(p.project_type,'-') || CHR(10) ||
           'Planned: ' || TO_CHAR(p.planned_start,'DD-Mon-YYYY') || ' to ' ||
              TO_CHAR(p.planned_finish,'DD-Mon-YYYY') || CHR(10) ||
           'Actual start: ' || TO_CHAR(p.actual_start,'DD-Mon-YYYY')
      INTO v_overview
      FROM pmis_projects p WHERE p.project_id = p_project_id;

    SELECT 'Deliverables accepted: ' ||
           SUM(CASE WHEN status='ACCEPTED' THEN 1 ELSE 0 END) || ' of ' || COUNT(*)
      INTO v_deliv
      FROM pmis_deliverables WHERE project_id = p_project_id;

    SELECT 'Tasks complete: ' ||
           SUM(CASE WHEN status='COMPLETE' THEN 1 ELSE 0 END) || ' of ' || COUNT(*) ||
           '. Overdue at closure: ' ||
           SUM(CASE WHEN status<>'COMPLETE' AND planned_finish<TRUNC(SYSDATE)
                    THEN 1 ELSE 0 END)
      INTO v_sched
      FROM pmis_tasks WHERE project_id = p_project_id;

    SELECT NVL(SUM(planned_cost),0), NVL(SUM(actual_cost),0)
      INTO v_pln, v_act FROM pmis_budget_lines WHERE project_id = p_project_id;
    v_cost := 'Budget: ' || v_pln || ' | Actual: ' || v_act ||
              CASE WHEN v_pln>0 THEN ' | Variance: ' || (v_pln - v_act) ELSE '' END;

    SELECT 'Risks total: ' || COUNT(*) ||
           ', closed: ' || SUM(CASE WHEN status='CLOSED' THEN 1 ELSE 0 END) ||
           ', occurred: ' || SUM(CASE WHEN status='OCCURRED' THEN 1 ELSE 0 END)
      INTO v_risk
      FROM pmis_risks WHERE project_id = p_project_id;

    SELECT COUNT(*) INTO v_exists FROM pmis_closure_reports WHERE project_id = p_project_id;
    IF v_exists = 0 THEN
      INSERT INTO pmis_closure_reports
        (project_id, project_overview, deliverables_summary, schedule_performance,
         cost_performance, risk_summary, status)
      VALUES
        (p_project_id, v_overview, v_deliv, v_sched, v_cost, v_risk, 'DRAFT')
      RETURNING closure_id INTO o_closure_id;
    ELSE
      UPDATE pmis_closure_reports
         SET project_overview     = v_overview,
             deliverables_summary  = v_deliv,
             schedule_performance  = v_sched,
             cost_performance      = v_cost,
             risk_summary          = v_risk,
             modified_by           = pmis_util.current_username,
             modified_date         = SYSTIMESTAMP
       WHERE project_id = p_project_id
      RETURNING closure_id INTO o_closure_id;
    END IF;

    pmis_util.log_activity(p_project_id, 'CLOSURE',
      'Closure report auto-populated from source modules', 'CLOSURE', o_closure_id);
  END populate_closure_report;

END pmis_biz;
/
