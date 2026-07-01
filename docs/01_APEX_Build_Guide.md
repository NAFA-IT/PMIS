# PMIS – APEX 24.2 Page-by-Page Build Guide

This guide builds the PMIS application in the App Builder. Every region's source
SQL, every process's PL/SQL, validations, dynamic actions and item settings are
provided verbatim. Build order matters only where noted.

**Conventions**
- App alias `PMIS`, theme *Universal Theme (42)*, nav = *Left side menu*.
- A page-0 (global) item **`P0_PROJECT_ID`** carries the "current project" across
  project-scoped pages (set it from the project list; reference it everywhere).
- Interactive Grids (IG) are used for register/log artifacts (fast inline edit);
  Forms for single-record artifacts; Wizards for Initiation.
- Buttons that mutate data are `Submit Page`; DML runs in **After Submit**
  processes calling packaged APIs. Never put business logic in the page.

---

## A. One-time application setup

### A.1 Create the application
App Builder → Create → New Application → Name `PSO PMIS`, Appearance: Universal
Theme, Navigation: *Side Menu*. Parsing schema `PMIS`.

### A.2 Static files & references
Shared Components → Static Application Files → upload `css/pmis.css`, `js/pmis.js`.
Then Shared Components → User Interface Attributes:
- CSS → File URLs: `#APP_FILES#css/pmis#MIN#`
- JavaScript → File URLs: `#APP_FILES#js/pmis#MIN#`
- JavaScript → Function and Global Variable Declaration:
  ```js
  apex.jQuery(function(){ pmis.startNotificationPoller(30); pmis.renderRagBadges(); });
  ```

### A.3 Global page item (Page 0)
Create Page 0 (Global Page) → add a hidden item **`P0_PROJECT_ID`** (Maintain
session state = *Per session*). Add a "Current project" display item in the nav
bar if desired.

### A.4 Authentication & Authorization
Configure authentication per **Developer Guide §4**. Create the five authorization
schemes from **Developer Guide §5**.

### A.5 Shared LOVs (Shared Components → Lists of Values)
Create these **dynamic** LOVs (reused across pages). All read the admin-maintained
reference table.

**`LOV_REF_GENERIC`** is not enough because each needs a domain filter, so create
one LOV per domain using this template (example for project type):

`LOV_PROJECT_TYPE` (type SQL Query):
```sql
select display_value d, code_value r
  from pmis_ref_codes
 where domain_code = 'PROJECT_TYPE' and is_active = 'Y'
 order by sort_order;
```
Repeat, changing the `domain_code`, for:
`LOV_STK_TYPE, LOV_IMPACT_LEVEL, LOV_SUPPORT_LEVEL, LOV_PROBABILITY,
LOV_RISK_CATEGORY, LOV_ISSUE_TYPE, LOV_PRIORITY, LOV_COST_CATEGORY,
LOV_COMM_FREQUENCY, LOV_COMM_MEDIUM, LOV_AUDIT_TYPE, LOV_LESSON_AREA,
LOV_SOURCE_TYPE, LOV_PROJECT_ROLE`.

**People/department LOVs:**

`LOV_USERS`:
```sql
select full_name || ' (' || username || ')' d, user_id r
  from pmis_users where is_active = 'Y' order by full_name;
```
`LOV_DEPARTMENTS`:
```sql
select dept_name d, dept_id r from pmis_departments
 where is_active = 'Y' order by dept_name;
```
`LOV_PROJECT_STATUS` (static): Draft;DRAFT, Submitted;SUBMITTED, Approved;APPROVED,
Active;ACTIVE, Closed;CLOSED, Rejected;REJECTED.

### A.6 Application Processes (Shared Components → Application Processes)
Used by `pmis.js` (AJAX callbacks). Process point = *Ajax Callback*.

**`GET_UNREAD_COUNT`**:
```sql
declare
  v_cnt number;
begin
  select count(*) into v_cnt
    from pmis_notifications
   where recipient_id = pmis_util.current_user_id
     and is_read = 'N'
     and channel in ('INAPP','BOTH');
  apex_json.open_object;
  apex_json.write('count', v_cnt);
  apex_json.close_object;
end;
```

**`MARK_NOTIFICATION_READ`**:
```sql
begin
  pmis_notify.mark_read(to_number(apex_application.g_x01));
  apex_json.open_object; apex_json.write('ok', 1); apex_json.close_object;
end;
```

### A.7 Navigation menu (Shared Components → Navigation Menu)
Create list entries grouped by phase (target = page numbers assigned below):

```
Home ─ Portfolio Dashboard (10)
Projects ─ My Projects (20)
Initiation ─ New Project Wizard (100) · Charter (110) · Business Case (120) · Stakeholders (130)
Planning ─ PMP (200) · Scope (210) · WBS (220) · Schedule/Gantt (230) · Budget (240)
           · Quality Plan (250) · Resource Plan (260) · Risk Register (270) · Comm Plan (280)
Execution ─ Status Reports (300) · Meetings (310) · Change Requests (320) · Issues (330) · Deliverables (340)
Monitoring ─ Performance (400) · Audits (410) · Corrective Actions (420)
Closure ─ Closure Report (500) · Lessons Learned (510) · Sign-off (520)
Inbox ─ Notification Centre (600)
Admin ─ Users & Roles (900) · Reference Codes (910) · Escalation Matrix (920) · Templates (930)
```
Give phase entries a `CAN_VIEW_PROJECT`/role condition where appropriate; Admin
entries use `IS_ADMIN`.

---

## B. Dashboards

### Page 10 – Portfolio / Executive Dashboard
Authorization: `IS_ADMIN` OR role EXEC/PMO (create a combined scheme or set
*Authorization* to a scheme returning true for those roles).

**Region 1 – KPI cards** (type *Static Content*, set Static ID `dashKpis`). Put a
*PL/SQL Dynamic Content* region instead, source:
```sql
declare
  v_total number; v_active number; v_red number; v_amber number; v_closed number;
begin
  select count(*),
         sum(case when status='ACTIVE' then 1 else 0 end),
         sum(case when overall_rag='RED' then 1 else 0 end),
         sum(case when overall_rag='AMBER' then 1 else 0 end),
         sum(case when status='CLOSED' then 1 else 0 end)
    into v_total, v_active, v_red, v_amber, v_closed
    from pmis_projects
   where pmis_sec.can_view_project(project_id) = 'Y';

  htp.p('<div class="pmis-kpi-grid">');
  htp.p('<div class="pmis-kpi"><div class="pmis-kpi__label">Total Projects</div><div class="pmis-kpi__value">'||v_total||'</div></div>');
  htp.p('<div class="pmis-kpi pmis-kpi--green"><div class="pmis-kpi__label">Active</div><div class="pmis-kpi__value">'||nvl(v_active,0)||'</div></div>');
  htp.p('<div class="pmis-kpi pmis-kpi--amber"><div class="pmis-kpi__label">At Risk (Amber)</div><div class="pmis-kpi__value">'||nvl(v_amber,0)||'</div></div>');
  htp.p('<div class="pmis-kpi pmis-kpi--red"><div class="pmis-kpi__label">Off Track (Red)</div><div class="pmis-kpi__value">'||nvl(v_red,0)||'</div></div>');
  htp.p('<div class="pmis-kpi"><div class="pmis-kpi__label">Closed</div><div class="pmis-kpi__value">'||nvl(v_closed,0)||'</div></div>');
  htp.p('</div>');
end;
```

**Region 2 – Projects health (Interactive Report)**:
```sql
select project_code, project_name, project_manager, lifecycle_status,
       percent_complete,
       '<span class="pmis-rag" data-rag="'||overall_rag||'"></span>' rag,
       open_risks, high_risks, open_issues, high_issues,
       deliverables_accepted||' / '||deliverables_total deliverables,
       budget_planned, budget_actual
  from pmis_vw_project_summary
 where pmis_sec.can_view_project(project_id) = 'Y'
 order by case overall_rag when 'RED' then 1 when 'AMBER' then 2 else 3 end;
```
Set the `rag` column *Escape special characters = No*. Add a *Chart* region
(Donut) using `select overall_rag, count(*) from pmis_vw_project_summary where
pmis_sec.can_view_project(project_id)='Y' group by overall_rag`.

**Region 3 – Pending approvals (mine)**: IR on `pmis_vw_my_approvals` filtered
`approver_id = pmis_util.current_user_id`.

### Page 20 – My Projects
Interactive Report; clicking a row sets `P0_PROJECT_ID` and redirects to the
project's Charter (110).
```sql
select p.project_id, p.project_code, p.project_name, p.lifecycle_status, p.status,
       p.overall_rag, p.percent_complete,
       (select full_name from pmis_users u where u.user_id = p.pm_user_id) pm
  from pmis_projects p
 where pmis_sec.can_view_project(p.project_id) = 'Y'
 order by p.modified_date desc nulls last, p.created_date desc;
```
Link column on `project_code` → Page 110, set items `P0_PROJECT_ID,P110_PROJECT_ID`
= `#PROJECT_ID#,#PROJECT_ID#`.

---

## C. Initiation phase

### Page 100 – New Project Wizard
A 2-step wizard (single page with two IG-less form regions or a Wizard template).
Authorization `IS_PM_OR_ADMIN`.

**Items (Page Designer):**
`P100_PROJECT_NAME` (Text, required), `P100_PROJECT_TYPE` (Select list, LOV
`LOV_PROJECT_TYPE`), `P100_SPONSOR_DEPT` (Select, `LOV_DEPARTMENTS`),
`P100_INDENTING_DEPT` (Select, `LOV_DEPARTMENTS`), `P100_PM_USER_ID` (Select,
`LOV_USERS`, default `pmis_util.current_user_id`), `P100_APPROVER_ID` (Select,
`LOV_USERS`, required), `P100_EST_BUDGET` (Number), `P100_PLANNED_START` (Date
Picker), `P100_PLANNED_FINISH` (Date Picker), `P100_SCORECARD_REF` (Text),
`P100_TEMPLATE` (Select from `select template_name d, template_code r from
pmis_templates where is_active='Y'`).

**Validation** – *Finish date after start* (type PL/SQL, returns error text):
```sql
begin
  if :P100_PLANNED_FINISH is not null and :P100_PLANNED_START is not null
     and :P100_PLANNED_FINISH < :P100_PLANNED_START then
    return 'Planned finish must be on or after planned start.';
  end if;
  return null;
end;
```

**Process (After Submit) – Create project** (calls the API):
```sql
declare
  v_project_id number; v_charter_id number;
begin
  pmis_biz.create_project(
    p_project_name   => :P100_PROJECT_NAME,
    p_project_type   => :P100_PROJECT_TYPE,
    p_sponsor_dept   => :P100_SPONSOR_DEPT,
    p_indenting_dept => :P100_INDENTING_DEPT,
    p_pm_user_id     => :P100_PM_USER_ID,
    p_approver_id    => :P100_APPROVER_ID,
    p_est_budget     => :P100_EST_BUDGET,
    p_planned_start  => :P100_PLANNED_START,
    p_planned_finish => :P100_PLANNED_FINISH,
    p_scorecard_ref  => :P100_SCORECARD_REF,
    p_template_code  => :P100_TEMPLATE,
    o_project_id     => v_project_id,
    o_charter_id     => v_charter_id);
  :P0_PROJECT_ID   := v_project_id;
  :P100_PROJECT_ID := v_project_id;
end;
```
**Branch** → Page 110 (Charter) with `P0_PROJECT_ID=&P100_PROJECT_ID.`. Success
message: "Project &P100_PROJECT_NAME. created. Complete the Charter."

### Page 110 – Project Charter (Form)
Authorization `CAN_VIEW_PROJECT`. Fetch the charter for `P0_PROJECT_ID`.

**Pre-render process – Fetch charter row** (Automatic Row Fetch won't know the
key), or use a *Form* region with source `pmis_charters`, where clause
`project_id = :P0_PROJECT_ID and version_no = 1`.

**Items** map to columns: `P110_CHARTER_ID` (hidden PK), `P110_OBJECTIVES`
(Rich Text/Textarea), `P110_HIGH_LEVEL_SCOPE`, `P110_DELIVERABLES`,
`P110_TIMELINE_START/FINISH` (Date), `P110_ESTIMATED_BUDGET` (Number),
`P110_KEY_STAKEHOLDERS`, `P110_SUCCESS_CRITERIA`, `P110_ASSUMPTIONS`,
`P110_CONSTRAINTS_TXT`, `P110_INITIAL_RISKS`, `P110_STATUS` (Display Only).

**Read-only when locked** – set each editable item's *Read Only* condition to:
```
Type: Expression (PL/SQL):  pmis_sec.can_edit_project(:P0_PROJECT_ID)='N'
```
(so a submitted/approved charter can't be edited).

**Buttons**: `SAVE` (visible when editable), `SUBMIT_APPROVAL` (visible when
`:P110_STATUS in ('DRAFT','REJECTED')` and user can edit).

**Process – Save (After Submit, when SAVE pressed)**: use *Automatic Row
Processing (DML)* on the form region, OR explicit:
```sql
begin
  pmis_sec.assert_can_edit(:P0_PROJECT_ID);
  update pmis_charters
     set objectives=:P110_OBJECTIVES, high_level_scope=:P110_HIGH_LEVEL_SCOPE,
         deliverables=:P110_DELIVERABLES, timeline_start=:P110_TIMELINE_START,
         timeline_finish=:P110_TIMELINE_FINISH, estimated_budget=:P110_ESTIMATED_BUDGET,
         key_stakeholders=:P110_KEY_STAKEHOLDERS, success_criteria=:P110_SUCCESS_CRITERIA,
         assumptions=:P110_ASSUMPTIONS, constraints_txt=:P110_CONSTRAINTS_TXT,
         initial_risks=:P110_INITIAL_RISKS, modified_by=pmis_util.current_username,
         modified_date=systimestamp
   where charter_id=:P110_CHARTER_ID;
end;
```

**Process – Submit for approval (when SUBMIT_APPROVAL pressed)**:
```sql
declare v_appr number; begin
  select approver_user_id into v_appr from pmis_projects where project_id=:P0_PROJECT_ID;
  pmis_wf.submit('CHARTER', :P110_CHARTER_ID, :P0_PROJECT_ID, v_appr);
end;
```
Add a **confirm** dynamic action on the button
(`pmis.confirmAction('Submit charter for approval?', function(){apex.page.submit('SUBMIT_APPROVAL');})`)
or use the built-in *Warn on Submit*.

**Region 2 – Business Case shortcut & Approval history**: an IR on
`pmis_approvals` for this entity:
```sql
select step_no, (select full_name from pmis_users u where u.user_id=a.approver_id) approver,
       action, comments, due_date, acted_date
  from pmis_approvals a
 where a.entity_type='CHARTER' and a.entity_id=:P110_CHARTER_ID
 order by step_no, created_date;
```

> **Approver experience** is centralised on the Notification Centre (Page 600) and
> a shared *Approve/Reject* modal (Page 610) described in §H — reused by every
> artifact so approvers act in one place.

### Page 120 – Business Case (Form)
Same pattern as the Charter. Region source `pmis_business_cases` filtered by
`project_id=:P0_PROJECT_ID and version_no=1`. Items for every column
(executive_summary, problem_statement, options_analysis, cost_capex/opex,
roi_pct, npv_amount, irr_pct, payback_months, recommendation, …).
`SUBMIT_APPROVAL` process:
```sql
declare v_appr number; begin
  select approver_user_id into v_appr from pmis_projects where project_id=:P0_PROJECT_ID;
  pmis_wf.submit('BUSINESS_CASE', :P120_BUSINESS_CASE_ID, :P0_PROJECT_ID, v_appr);
end;
```
**Computation (optional) – payback/ROI display** can be derived on-change with a
dynamic action; storage is manual per the scope.

### Page 130 – Stakeholder Register (Interactive Grid)
Editable IG, source:
```sql
select stakeholder_id, project_id, stakeholder_name, role_title, organisation,
       stakeholder_type, impact_level, support_level, comm_strategy, email, phone,
       is_active
  from pmis_stakeholders
 where project_id = :P0_PROJECT_ID
 order by stakeholder_name;
```
IG settings: enable Edit; set `stakeholder_id` PK (hidden), `project_id` default
`:P0_PROJECT_ID`. Column LOVs: `stakeholder_type`→`LOV_STK_TYPE`,
`impact_level`→`LOV_IMPACT_LEVEL`, `support_level`→`LOV_SUPPORT_LEVEL`.
Save uses the IG's automatic *Save Interactive Grid Data* process (region must be
based on the table `pmis_stakeholders`). Add a *server-side condition* on the Save
button: `pmis_sec.can_edit_project(:P0_PROJECT_ID)='Y'`.

---

## D. Planning phase

### Page 200 – Project Management Plan (Form)
Form on `pmis_pmp` (`project_id=:P0_PROJECT_ID and version_no=1`). Rich-text items
for each management-area column. `SUBMIT_APPROVAL` → `pmis_wf.submit('PMP',...)`.
On PMP approval the schedule/scope are considered baselined by governance.

### Page 210 – Scope Statement (Form + action)
Form on `pmis_scope_statements`. Add button **`BASELINE`** (visible when
`:P210_STATUS='DRAFT'` and can edit) → process:
```sql
begin
  pmis_sec.assert_can_edit(:P0_PROJECT_ID);
  update pmis_scope_statements
     set is_baselined='Y', status='APPROVED', is_locked='Y'
   where scope_id=:P210_SCOPE_ID;
  -- seed deliverables register from WBS deliverable nodes
  pmis_biz.seed_deliverables_from_scope(:P0_PROJECT_ID, :P210_SCOPE_ID);
end;
```
Change control: editable items get read-only condition
`pmis_sec.can_edit_project(:P0_PROJECT_ID)='N' or :P210_IS_BASELINED='Y'`.

### Page 220 – Work Breakdown Structure (Tree + IG)
**Region 1 – WBS Tree** (native *Tree* region):
```sql
select case when connect_by_isleaf = 1 then 0
            when level = 1 then 1 else -1 end as status,
       level,
       wbs_code || '  ' || wbs_name as title,
       null as icon,
       wbs_id as value,
       wbs_name as tooltip,
       null as link
  from pmis_wbs
 where project_id = :P0_PROJECT_ID
 start with parent_wbs_id is null
connect by prior wbs_id = parent_wbs_id
 order siblings by sort_order, wbs_code;
```
**Region 2 – Editable IG** on `pmis_wbs` (columns: parent via `LOV_WBS_PARENT`
below, wbs_name, is_deliverable Y/N switch, owner_user_id→`LOV_USERS`,
description, wbs_dictionary). `wbs_code` is read-only (generated).

`LOV_WBS_PARENT` (page-scoped SQL LOV, uses bind):
```sql
select wbs_code||' '||wbs_name d, wbs_id r
  from pmis_wbs where project_id = :P0_PROJECT_ID order by wbs_code;
```
**Process (before IG save) – assign WBS codes** for new rows. Easiest: a *row
process* isn't available in IG, so use a table trigger-like approach — add an
**After Submit** PL/SQL process that fills any null codes:
```sql
begin
  for r in (select wbs_id, parent_wbs_id from pmis_wbs
             where project_id=:P0_PROJECT_ID and wbs_code is null
             order by parent_wbs_id nulls first, wbs_id) loop
    update pmis_wbs
       set wbs_code = pmis_biz.next_wbs_code(:P0_PROJECT_ID, r.parent_wbs_id)
     where wbs_id = r.wbs_id;
  end loop;
end;
```
(Place it to run **after** the IG "Save" process.)

### Page 230 – Project Schedule / Gantt
**Region 1 – Tasks IG** on `pmis_tasks` (`project_id=:P0_PROJECT_ID`). Columns:
task_name, wbs_id (`LOV_WBS_PARENT`), is_milestone (switch), planned_start,
planned_finish, duration_days, percent_complete, owner_user_id (`LOV_USERS`),
status (`Not Started;NOT_STARTED,In Progress;IN_PROGRESS,Complete;COMPLETE`),
baseline_start/finish (read-only display).

**Region 2 – Dependencies IG** on `pmis_task_dependencies` with predecessor/
successor `LOV` scoped to the project's tasks, `dep_type` static LOV FS/SS/FF/SF.

**Region 3 – Gantt chart** (*Static Content*, Static ID `ganttContainer`).
Add an **After Refresh / On Page Load Dynamic Action** → *Execute JavaScript*:
```js
apex.server.process('GET_GANTT', {x01: $v('P0_PROJECT_ID')}, {
  dataType:'json',
  success:function(d){ pmis.renderGantt('#ganttContainer', d.tasks); }
});
```
Create Ajax Callback process **`GET_GANTT`**:
```sql
declare v_pid number := to_number(apex_application.g_x01); begin
  apex_json.open_object; apex_json.open_array('tasks');
  for t in (
    select task_name, to_char(planned_start,'YYYY-MM-DD') start_d,
           to_char(planned_finish,'YYYY-MM-DD') fin_d,
           to_char(baseline_start,'YYYY-MM-DD') bstart,
           to_char(baseline_finish,'YYYY-MM-DD') bfin,
           nvl(percent_complete,0) pct, is_milestone,
           case when status<>'COMPLETE' and planned_finish<trunc(sysdate)
                then 'Y' else 'N' end late
      from pmis_tasks
     where project_id = v_pid and is_summary='N'
     order by planned_start nulls last, sort_order) loop
    apex_json.open_object;
    apex_json.write('name', t.task_name);
    apex_json.write('start', t.start_d);
    apex_json.write('finish', t.fin_d);
    apex_json.write('base_start', t.bstart);
    apex_json.write('base_finish', t.bfin);
    apex_json.write('pct', t.pct);
    apex_json.write('milestone', t.is_milestone);
    apex_json.write('late', t.late);
    apex_json.close_object;
  end loop;
  apex_json.close_array; apex_json.close_object;
end;
```
**Button `SET_BASELINE`** (PM only) → process:
```sql
begin
  pmis_sec.assert_can_edit(:P0_PROJECT_ID);
  update pmis_tasks
     set baseline_start = planned_start, baseline_finish = planned_finish
   where project_id = :P0_PROJECT_ID;
  pmis_biz.recompute_project(:P0_PROJECT_ID);
end;
```
**Team progress update**: TEAM members may edit only `percent_complete`/`status`
of their own tasks. Implement with an IG *server-side condition* on non-owner
columns, or a dedicated "My Tasks" page (see Page 20 area) editing
`pmis_vw_my_tasks`. After save, run `pmis_biz.recompute_project(:P0_PROJECT_ID)`.

### Page 240 – Budget / Cost Baseline
**Region 1 – Budget header** (Form on `pmis_budgets`, one row per project v1;
total_budget display = sum of lines). **Region 2 – Budget lines IG** on
`pmis_budget_lines`: category (`LOV_COST_CATEGORY`), line_description,
planned_cost, actual_cost (read-only unless ADMIN — synced from finance),
wbs_id (`LOV_WBS_PARENT`), phase_timeline. After Save process recomputes header:
```sql
begin
  update pmis_budgets
     set total_budget = (select nvl(sum(planned_cost),0) from pmis_budget_lines
                          where budget_id = :P240_BUDGET_ID)
   where budget_id = :P240_BUDGET_ID;
end;
```

### Page 250 – Quality Management Plan (Form + dual approval)
Form on `pmis_quality_plans` + child IG `pmis_quality_criteria`.
Workflow uses two steps (HoD then QC Head). Buttons:
- `FORWARD_HOD` (PM): `update ... set status='HOD_APPROVED'` then route to QC.
- `SUBMIT_QC` → `pmis_wf.submit('QPLAN', :P250_QUALITY_PLAN_ID, :P0_PROJECT_ID,
  <qc_user_id>, 'QC', 1);` where qc_user_id comes from `pmis_projects.qc_user_id`.
Criteria IG links inspection points to schedule tasks (`linked_task_id`).

### Page 260 – Resource Plan
Two IGs on the same page: **Human Resources** (`pmis_resource_hr`: role_position,
num_resources, skills_required, period_from/to, source_type→`LOV_SOURCE_TYPE`,
staffing_status static `Employed;EMPLOYED,To be hired;TO_BE_HIRED`, member_names)
and **Equipment/Material** (`pmis_resource_equipment`). Both filtered by
`project_id=:P0_PROJECT_ID`. A `SUBMIT_RESOURCE_PLAN` button just commits (IG save)
and logs activity.

### Page 270 – Risk Register (Interactive Grid)
Source:
```sql
select risk_id, project_id, risk_code, risk_description, risk_category,
       probability, impact, risk_score, risk_priority, risk_owner_id,
       mitigation_plan, contingency_plan, target_date, status
  from pmis_risks
 where project_id = :P0_PROJECT_ID
 order by risk_score desc nulls last, risk_code;
```
Columns: `risk_category`→`LOV_RISK_CATEGORY`, `probability`→`LOV_PROBABILITY`,
`impact`→`LOV_IMPACT_LEVEL`, `risk_owner_id`→`LOV_USERS`, `status` static
`Open;OPEN,Mitigating;MITIGATING,Occurred;OCCURRED,Closed;CLOSED`. `risk_code`,
`risk_score`, `risk_priority` read-only (trigger computes score on save).
**Button `RISK_TO_ISSUE`** (row action / page button using selected risk id in
`P270_SELECTED_RISK`):
```sql
declare v_iss number; begin
  pmis_biz.risk_to_issue(:P270_SELECTED_RISK, v_iss);
end;
```
Add a filter/highlight for HIGH priority (IG highlight rule
`risk_priority = 'HIGH'` → red).

### Page 280 – Communication Plan (IG)
Source `pmis_comm_plan` filtered by project. Columns: stakeholder_id (LOV of this
project's stakeholders), audience_text, info_content, frequency→
`LOV_COMM_FREQUENCY`, medium→`LOV_COMM_MEDIUM`, owner_user_id→`LOV_USERS`,
next_due_date. The escalation/mail job reads `next_due_date` to prompt the owner.

---

## E. Execution phase

### Page 300 – Status Reports
**Region 1 – Report list** (IR on `pmis_status_reports` for project).
**Button `GENERATE`** opens a modal (Page 305) collecting `period_from/to`;
its process:
```sql
declare v_id number; begin
  pmis_biz.generate_status_report(:P0_PROJECT_ID, :P305_FROM, :P305_TO, v_id);
  :P305_STATUS_REPORT_ID := v_id;
end;
```
Branch to Page 305 edit mode where the PM adds narrative (accomplishments,
planned_next, current_issues …), then **`ISSUE`** button:
```sql
begin
  update pmis_status_reports
     set status='ISSUED', issued_by=pmis_util.current_user_id, issued_date=systimestamp
   where status_report_id=:P305_STATUS_REPORT_ID;
  -- distribute to stakeholders per communication plan
  pmis_notify.enqueue_project(:P0_PROJECT_ID,'INFO',
     'Status Report issued','A new status report is available in PMIS.',
     null,'STATUS_REPORT', :P305_STATUS_REPORT_ID);
end;
```

### Page 310 – Meeting Minutes (Master-Detail)
Master Form on `pmis_meetings` + child IG on `pmis_meeting_actions`
(action_desc, responsible_id→`LOV_USERS`, due_date, status). Buttons:
- `FINALIZE` → `update pmis_meetings set status='FINALIZED', finalized_by=...,
  finalized_date=systimestamp; ` then `pmis_notify.enqueue_project(...,'INFO',
  'Meeting minutes published',...)`.
- Action-item notifications fire automatically via `pmis_mtg_act_air` trigger.

### Page 320 – Change Requests (Report + Form)
IR **Change Log** on `pmis_change_requests`; Form (Page 325) to create/edit a CR.
`SUBMIT` button → `pmis_wf.submit('CR', :P325_CR_ID, :P0_PROJECT_ID, <approver>);`
Approver decides via the shared modal (§H); on approve the CR status→APPROVED.
Impact fields (scope/schedule/cost/quality/resources), priority (`LOV_PRIORITY`),
linked_task_id/linked_issue_id for traceability.

### Page 330 – Issue Log (Interactive Grid)
Source `pmis_issues` for project. Columns per scope: issue_desc, issue_type→
`LOV_ISSUE_TYPE`, priority→`LOV_PRIORITY`, impact_desc, issue_owner_id→`LOV_USERS`,
action_plan, status static (`Open;OPEN,In Progress;IN_PROGRESS,On Hold;ON_HOLD,
Resolved;RESOLVED,Closed;CLOSED`). `resolution_date`/`resolution_details` shown
only when status in (RESOLVED,CLOSED) — use IG column *server-side condition* or a
detail form. `is_lesson` switch to flag for closure. Codes auto (trigger).
**Escalate to Change** button creates a linked CR:
```sql
declare v_cr number; begin
  insert into pmis_change_requests(project_id, title, reason, originator_id,
     linked_issue_id, status)
  values(:P0_PROJECT_ID, 'From issue '||:P330_ISSUE_CODE,
     'Raised to resolve issue '||:P330_ISSUE_CODE, pmis_util.current_user_id,
     :P330_SELECTED_ISSUE, 'DRAFT')
  returning cr_id into v_cr;
  update pmis_issues set linked_cr_id=v_cr where issue_id=:P330_SELECTED_ISSUE;
end;
```

### Page 340 – Deliverables Register (IG + acceptance)
Source `pmis_deliverables` for project. Columns: deliverable_name, description,
wbs_id, due_date, owner_user_id→`LOV_USERS`, status (static list incl. DELIVERED/
ACCEPTED/REJECTED), completion_date, acceptance_date (read-only), accepted_by_id
(read-only), notes. Auto-seeded from scope baseline (Page 210).
**Acceptance flow**: owner sets status `DELIVERED` → trigger notifies acceptor.
Acceptor (indenting dept / approver) uses **Accept/Reject** buttons →
`pmis_wf.approve/reject('DELIVERABLE', :id)` (or direct status update). A KPI
"X of Y deliverables accepted" comes from `pmis_vw_project_summary`.

---

## F. Monitoring & Controlling

### Page 400 – Performance Reports
IR on `pmis_performance_reports`. **`GENERATE`** button (modal Page 405 collects
`as_of_date`):
```sql
declare v_id number; begin
  pmis_biz.generate_performance_report(:P0_PROJECT_ID, :P405_AS_OF, v_id);
end;
```
Detail page shows EVM metrics (SPI, CPI, SV, CV), deliverable/risk/issue counts,
and charts: S-curve (planned vs actual cost) and milestone slip. Add a narrative
textarea; **`ISSUE`** distributes via `pmis_notify.enqueue_project`.

Charts (region type *Chart*, Line): planned vs actual cost over time can be built
from `pmis_status_reports`/`pmis_performance_reports` snapshots:
```sql
select as_of_date x, budget_total planned, actual_cost actual
  from pmis_performance_reports
 where project_id=:P0_PROJECT_ID order by as_of_date;
```

### Page 410 – Audit Reports (IG/Form)
`pmis_audits`: audit_type→`LOV_AUDIT_TYPE`, auditor_name, audit_scope, findings,
observations, rating, actions_required, responsible_id→`LOV_USERS`, followup_date,
status. Attach the formal audit file via the Attachments region (§G). Serious
findings: a button to raise a linked Issue.

### Page 420 – Corrective Action Plans (Form)
`pmis_corrective_actions`: trigger_ref, objective, action_items,
resource_budget_adj, timeline_adj, monitoring_plan, linked_audit_id,
linked_cr_id. Notify stakeholders on creation. A dashboard rule flags projects
RED for 2 periods to *recommend* a CAP.

---

## G. Closure phase & shared components

### Page 500 – Project Closure Report (Form)
**Button `POPULATE`** (PM):
```sql
declare v_id number; begin
  pmis_biz.populate_closure_report(:P0_PROJECT_ID, v_id);
  :P500_CLOSURE_ID := v_id;
end;
```
Auto-filled: overview, deliverables/schedule/cost/risk summaries. PM fills
quality_performance, key_achievements, challenges, lessons_summary,
stakeholder_satisfaction, admin_closure; editable final_actual_finish/cost.
**`SUBMIT`** → `pmis_wf.submit('CLOSURE', :P500_CLOSURE_ID, :P0_PROJECT_ID,
<indenting_dept_hod>)`. On approval, the engine archives the project (read-only).

### Page 510 – Lessons Learned (IG + repository search)
**Region 1 – This project's lessons** (IG on `pmis_lessons_learned`): category
(`Success;SUCCESS,Challenge;CHALLENGE,Recommendation;RECOMMENDATION`),
lesson_area→`LOV_LESSON_AREA`, lesson_text, recommendation, contributors,
keywords. **Region 2 – Repository search** (IR across all projects, view-only):
```sql
select p.project_code, l.lesson_category, l.lesson_area, l.lesson_text,
       l.recommendation, l.created_date
  from pmis_lessons_learned l join pmis_projects p on p.project_id=l.project_id
 where (:P510_SEARCH is null
        or upper(l.lesson_text||' '||l.keywords) like '%'||upper(:P510_SEARCH)||'%')
 order by l.created_date desc;
```

### Page 520 – Sign-off (Form + signatories)
Form on `pmis_signoffs` + IG `pmis_signoff_signatories` (user_id→`LOV_USERS`,
sign_order). **`INITIATE`** sets status IN_SIGNOFF and notifies the first
signatory. Each signatory sees an **`E-SIGN`** button on their notification →
process records signature:
```sql
begin
  update pmis_signoff_signatories
     set sign_status='SIGNED', signed_date=systimestamp, sign_comments=:P520_COMMENT
   where signoff_id=:P520_SIGNOFF_ID and user_id=pmis_util.current_user_id;
  -- when all signed, complete
  if not exists (select 1 from pmis_signoff_signatories
                  where signoff_id=:P520_SIGNOFF_ID and sign_status<>'SIGNED') then
    update pmis_signoffs set status='COMPLETED', completed_date=systimestamp
     where signoff_id=:P520_SIGNOFF_ID;
    update pmis_projects set status='CLOSED', lifecycle_status='CLOSED', is_locked='Y'
     where project_id=:P0_PROJECT_ID;
  end if;
end;
```
(`exists` shown for clarity — implement with a `count(*)` into a variable.)

### Shared – Attachments region (add to any artifact page)
Reusable region (type IG or Report + file upload item). Upload process:
```sql
begin
  insert into pmis_attachments(project_id, entity_type, entity_id, file_name,
     mime_type, file_size, file_blob, description, is_confidential)
  select :P0_PROJECT_ID, :PXX_ENTITY_TYPE, :PXX_ENTITY_ID, filename, mime_type,
         dbms_lob.getlength(blob_content), blob_content, :PXX_ATT_DESC, 'N'
    from apex_application_temp_files
   where name = :PXX_FILE_BROWSE;
end;
```
Download link column → `application/octet-stream` BLOB download, gated by
`pmis_sec.can_view_project(:P0_PROJECT_ID)='Y'`.

---

## H. Notification Centre & the shared Approval modal

### Page 600 – Notification Centre
IR on `pmis_vw_my_notifications` filtered `recipient_id = pmis_util.current_user_id`
ordered `queued_date desc`. Render each row with the CSS classes; a *Row-click*
dynamic action calls `pmis.markRead(#NOTIFICATION_ID#, 'notifRegion')` and, when a
`deep_link`/`entity` exists, redirects to the artifact. Add a bell icon in the nav
bar with `<span id="pmis-notif-badge" class="pmis-notif-badge"></span>`; the
poller in A.2 keeps the count fresh.

### Page 610 – Approve / Reject / Request Changes (modal, shared)
This single modal services **every** artifact type. Open it from any approval list
passing `P610_APPROVAL_ID`.

**Pre-render** fetches context:
```sql
select a.entity_type, a.entity_id, a.project_id,
       p.project_code||' - '||p.project_name
  into :P610_ENTITY_TYPE, :P610_ENTITY_ID, :P610_PROJECT_ID, :P610_PROJECT_LABEL
  from pmis_approvals a join pmis_projects p on p.project_id=a.project_id
 where a.approval_id = :P610_APPROVAL_ID;
```
Items: `P610_COMMENTS` (Textarea). Buttons `APPROVE`, `REJECT`, `REQUEST_CHANGES`.

Processes (each conditional on its button):
```sql
-- APPROVE
begin pmis_wf.approve(:P610_APPROVAL_ID, :P610_COMMENTS); end;
-- REJECT  (comments required — add a validation)
begin pmis_wf.reject(:P610_APPROVAL_ID, :P610_COMMENTS); end;
-- REQUEST_CHANGES
begin pmis_wf.request_changes(:P610_APPROVAL_ID, :P610_COMMENTS); end;
```
Authorization: page condition `exists` that the current user is the approver or
ADMIN:
```sql
return pmis_sec.is_admin
    or pmis_util.current_user_id = (select approver_id from pmis_approvals
                                     where approval_id = :P610_APPROVAL_ID);
```
Because the engine handles the artifact-specific status changes, this one modal is
all approvers ever need — on mobile too.

---

## I. Admin pages

- **Page 900 – Users & Roles**: IG on `pmis_users`; child IG/shuttle for
  `pmis_user_roles`. `IS_ADMIN` only.
- **Page 910 – Reference Codes**: master IG `pmis_ref_domains`, detail IG
  `pmis_ref_codes`. This is how admins add dropdown values without a deployment.
- **Page 920 – Escalation Matrix**: IG on `pmis_escalation_matrix` (entity_type,
  tat_days, reminder cadence, max_reminders, escalate role). Satisfies the scope's
  "admin shall have rights to update TAT tables".
- **Page 930 – Templates**: IG on `pmis_templates`.
- **Page 940 – Audit Trail viewer**: IR on `pmis_audit_trail` with date/user/entity
  filters (`IS_ADMIN`/PMO). Read-only.

---

## J. Mobile & responsive notes
Universal Theme is responsive out of the box. Additionally:
- Keep approval, issue-logging and task-progress pages simple (single column) so
  they work one-handed on a phone (the shared approval modal, Page 610, is ideal).
- Enable image upload on Issues/Deliverables attachments so site engineers can
  attach photos as evidence (`accept="image/*" capture` on the file item).
- The bell badge + push-style in-app notifications keep field users current.
- Consider Progressive Web App (Shared Components → PWA) to add "install to home
  screen" and offline shell.

---

## K. Build checklist (tick as you go)
- [ ] App created, static files referenced, poller wired (A)
- [ ] Authentication (AD/SAML) + post-auth hook (Dev Guide §4)
- [ ] 5 authorization schemes (Dev Guide §5)
- [ ] All shared LOVs (A.5) + 2 app processes (A.6) + nav menu (A.7)
- [ ] Dashboards 10, 20
- [ ] Initiation 100–130
- [ ] Planning 200–280 (Gantt + WBS tree + risk scoring verified)
- [ ] Execution 300–340 (approval routing verified end-to-end)
- [ ] Monitoring 400–420
- [ ] Closure 500–520 (auto-population + archive verified)
- [ ] Notification Centre 600 + shared Approval modal 610
- [ ] Admin 900–940
- [ ] Edit `16_jobs.sql` PMIS_APP_ID and run; confirm jobs enabled
- [ ] Smoke test from Dev Guide §10

You now have a complete, phase-by-phase PMIS: backend schema + PL/SQL API layer +
automation, and an APEX front end wired to it, following Oracle best practices.
