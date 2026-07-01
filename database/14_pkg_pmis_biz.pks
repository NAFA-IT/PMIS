--------------------------------------------------------------------------------
-- PMIS_BIZ : domain/business logic
-- Project creation, computed fields (risk score, roll-ups, RAG), auto-population
-- of derived artifacts (deliverables from scope, status/performance/closure reports),
-- and inter-artifact automation (risk -> issue, CR -> scope version).
--------------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pmis_biz AS

  -- Create a project + its initiating charter in one call (Initiation wizard).
  -- Returns the new project_id; also adds the PM as a project member.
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
                            o_charter_id     OUT NUMBER);

  -- Recompute a risk's score & priority from probability/impact reference weights.
  PROCEDURE recompute_risk (p_risk_id IN NUMBER);

  -- Convert a risk that has OCCURRED into an Issue Log entry (returns issue_id).
  PROCEDURE risk_to_issue (p_risk_id IN NUMBER, o_issue_id OUT NUMBER);

  -- Roll up schedule % complete and RAG onto the project master. Cheap enough to
  -- call from task/deliverable save processes and from the nightly job.
  PROCEDURE recompute_project (p_project_id IN NUMBER);

  -- Seed the Deliverables Register from a baselined Scope Statement / WBS.
  PROCEDURE seed_deliverables_from_scope (p_project_id IN NUMBER, p_scope_id IN NUMBER);

  -- Generate the next WBS code for a node given its parent (1, 1.1, 1.1.2 ...).
  FUNCTION next_wbs_code (p_project_id IN NUMBER, p_parent_wbs_id IN NUMBER) RETURN VARCHAR2;

  -- Create (or refresh) a Status Report for a period with auto metrics pre-filled.
  PROCEDURE generate_status_report (p_project_id IN NUMBER,
                                    p_period_from IN DATE,
                                    p_period_to   IN DATE,
                                    o_status_report_id OUT NUMBER);

  -- Compute & store a Performance Report (EVM-style) as of a date.
  PROCEDURE generate_performance_report (p_project_id IN NUMBER,
                                        p_as_of_date IN DATE,
                                        o_perf_report_id OUT NUMBER);

  -- Auto-populate the closure report from all source modules (PM adds narrative).
  PROCEDURE populate_closure_report (p_project_id IN NUMBER, o_closure_id OUT NUMBER);

END pmis_biz;
/
