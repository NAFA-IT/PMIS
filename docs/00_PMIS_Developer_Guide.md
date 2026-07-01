# PMIS – Oracle APEX 24.2 / Oracle 19c – Developer Guide

**Project Management Information System for Pakistan State Oil (PSO)**
Complete backend + front-end implementation covering the full project
lifecycle: Initiation → Planning → Execution → Monitoring & Controlling → Closure,
with workflow-based approvals, notifications/escalations, dashboards and reporting.

This guide is the entry point. It explains the architecture, the install order,
the security model, and the automation. The **page-by-page** APEX build
instructions live in [`01_APEX_Build_Guide.md`](01_APEX_Build_Guide.md).

---

## 1. Solution architecture

```
┌──────────────────────────────────────────────────────────────────────┐
│  APEX 24.2 Application (Universal Theme, responsive, mobile-ready)      │
│  Parsing schema = PMIS                                                  │
│                                                                        │
│   Navigation menu (per lifecycle phase)                                │
│   ├─ Dashboards (PM / Team / Executive / PMO portfolio)                │
│   ├─ Initiation  : Charter, Business Case, Stakeholder Register        │
│   ├─ Planning    : PMP, Scope, WBS, Schedule/Gantt, Budget, Quality,   │
│   │                Resource Plan, Risk Register, Communication Plan     │
│   ├─ Execution   : Status Reports, Meetings, Change Requests, Issues,   │
│   │                Deliverables                                         │
│   ├─ Monitoring  : Performance Reports, Audits, Corrective Actions      │
│   ├─ Closure     : Closure Report, Lessons Learned, Sign-off           │
│   ├─ Notification Centre (in-app inbox)                                 │
│   └─ Admin       : Users/Roles, Reference Codes, Escalation Matrix      │
└───────────────┬────────────────────────────────────────────────────────┘
                │  page processes call PL/SQL APIs only (thin pages)
┌───────────────▼────────────────────────────────────────────────────────┐
│  PL/SQL API layer (packages)                                           │
│   pmis_util   – session ctx, business codes, ref LOVs, audit/activity   │
│   pmis_sec    – RBAC authorization (page + process conditions)          │
│   pmis_wf     – generic submit/approve/reject/request-changes engine    │
│   pmis_notify – notification queue + APEX_MAIL flush + escalations      │
│   pmis_biz    – domain logic, computed fields, auto-population          │
└───────────────┬────────────────────────────────────────────────────────┘
┌───────────────▼────────────────────────────────────────────────────────┐
│  Oracle 19c schema (PMIS)                                              │
│   ~45 tables + views + triggers + DBMS_SCHEDULER jobs                   │
│   Reference/lookup driven, fully audited, project-segmented             │
└──────────────────────────────────────────────────────────────────────┘
```

### Design principles (best practices applied)
- **Thin pages, thick DB.** Pages never contain business rules. Every insert/
  update/approval calls a packaged API. This keeps logic testable, reusable by
  the mobile UI and by future REST integrations, and consistent.
- **Configuration-driven UI.** All dropdowns read from `PMIS_REF_CODES`
  (admin editable) — no hard-coded lists in pages.
- **Single authorization surface.** Every page/region/process condition calls
  `pmis_sec.*`. Change a rule once, everywhere honours it.
- **Everything audited.** `PMIS_AUDIT_TRAIL` records who/what/when; approvals are
  electronic signatures with timestamp + identity.
- **Automation, not chasing.** A workflow engine + scheduler jobs send approval
  requests, reminders, and escalations per an admin-maintainable TAT matrix.
- **Integration-ready.** No hard dependency on ERP/HR/AD; hooks and an isolated
  schema allow phased integration later (see §8).

---

## 2. Repository layout

```
database/                 -- run in numeric order (00_install.sql orchestrates)
  00_install.sql           Master runner
  01_user_and_grants.sql   Schema owner + privileges (run as DBA)
  02_reference_tables.sql   Lookups, domains, departments
  03_core_tables.sql        Users, roles, projects, membership (RBAC)
  04_initiation_tables.sql  Charter, Business Case, Stakeholders
  05_planning_tables.sql    PMP, Scope, WBS, Schedule, Budget, Quality,
                            Resource, Risk, Communication
  06_execution_tables.sql   Status, Meetings, Change Requests, Issues, Deliverables
  07_monitoring_closure_tables.sql  Performance, Audit, CAP, Closure, Lessons, Sign-off
  08_crosscutting_tables.sql        Approvals, Notifications, Escalation matrix,
                            Attachments, Audit trail, Activity, Templates, Counters
  09_views.sql              Dashboard/reporting views
  10..14_pkg_*.pks/.pkb     PL/SQL packages (util, sec, wf, notify, biz)
  15_triggers.sql           Audit/code/notification triggers
  16_jobs.sql               DBMS_SCHEDULER jobs (edit PMIS_APP_ID first)
  17_seed_data.sql          Reference data, roles, escalation matrix, admin user
apex/
  css/pmis.css              Custom theme layer
  js/pmis.js                Client helpers (Gantt, notifications, badges)
docs/
  00_PMIS_Developer_Guide.md  (this file)
  01_APEX_Build_Guide.md      Page-by-page build with all SQL/PLSQL/DA/validations
```

---

## 3. Installation

### 3.1 Prerequisites
- Oracle Database **19c** (PDB), Oracle **APEX 24.2** installed on the instance.
- **ORDS** running (for APEX web access).
- A DBA account to create the schema and configure APEX email.
- SMTP settings configured in **APEX Administration → Instance Settings → Email**
  (host, port, from-address ACL) so `APEX_MAIL` and the mail job can send.

### 3.2 Database objects
```sh
# Connect as DBA in the target PDB and run the master script.
sqlplus sys/<pwd>@<PDB> as sysdba
SQL> @database/00_install.sql
```
The master script:
1. Creates the `PMIS` schema + grants (**change the default password**).
2. Builds all tables (correct FK order; deferred cross-links handled).
3. Compiles all package **specs first, then bodies** (clean cross-references).
4. Creates triggers, then seed data.
5. Prints an invalid-object report (should be empty).

> `16_jobs.sql` is intentionally **not** finalised here: the scheduler jobs need
> your imported application id. Import the APEX app first (§3.3), then run
> `16_jobs.sql` after editing `DEFINE PMIS_APP_ID`.

### 3.3 APEX application
There are two supported paths:

**A. Build from the guide (recommended for learning/ownership).**
Follow [`01_APEX_Build_Guide.md`](01_APEX_Build_Guide.md) page by page in the
App Builder. Every region's SQL, every process's PL/SQL, validations and dynamic
actions are given verbatim.

**B. Scripted shell + import.** Create a new application (parsing schema `PMIS`,
Universal Theme), upload `apex/css/pmis.css` and `apex/js/pmis.js` as static
application files, add the reference to them in the application UI attributes,
then build pages per the guide. (A full `f100.sql` export is produced by APEX
once you build; commit it under `apex/` for repeatable deployment.)

### 3.4 Post-import wiring
1. **Static files**: Shared Components → Static Application Files → upload
   `css/pmis.css` and `js/pmis.js`.
2. **UI attributes**: Shared Components → User Interface Attributes →
   *Cascading Style Sheets* add `#APP_FILES#css/pmis#MIN#`;
   *JavaScript → File URLs* add `#APP_FILES#js/pmis#MIN#`.
3. **Authentication**: set to your corporate scheme (see §4).
4. **Application processes**: add `GET_UNREAD_COUNT` and
   `MARK_NOTIFICATION_READ` (code in the build guide, §Notification Centre).
5. **Scheduler**: edit `database/16_jobs.sql` → set `PMIS_APP_ID` to your app id,
   run it as `PMIS`. Confirm jobs:
   ```sql
   SELECT job_name, enabled, next_run_date FROM user_scheduler_jobs;
   ```

---

## 4. Authentication & user provisioning

The scope calls for **Active Directory single sign-on**. In APEX 24.2 use one of:
- **SAML Sign-In** (AzureAD/ADFS) — recommended, modern SSO.
- **HTTP Header / SSO** if fronted by a reverse proxy that injects the identity.
- **LDAP Directory** authentication scheme (direct AD bind) for intranet.

Whichever is chosen, add a **Post-Authentication Procedure** so PMIS mirrors the
directory user locally (needed for FK references, notifications, membership):

```sql
-- Authentication Scheme → Post-Authentication Procedure Name:
--   pmis_login_hook
CREATE OR REPLACE PROCEDURE pmis_login_hook AS
BEGIN
  pmis_sec.sync_current_user(
    p_full_name => APEX_UTIL.GET_SESSION_STATE('AI_FULL_NAME'),  -- if provided by IdP
    p_email     => APEX_UTIL.GET_SESSION_STATE('AI_EMAIL'));
END;
/
```
`pmis_util.current_user_id` also auto-provisions a minimal row on first use, so
the system is safe even before the hook is wired.

De-provisioning: when an AD account is disabled, SSO simply denies login; set
`PMIS_USERS.is_active = 'N'` (or an AD-sync job) to remove them from LOVs.

---

## 5. Authorization (RBAC) model

Two layers, both enforced through `pmis_sec`:

| Layer | Stored in | Purpose |
|-------|-----------|---------|
| **Global roles** | `PMIS_USER_ROLES` → `PMIS_ROLES` | ADMIN, PMO, PM, APPROVER, QC, TEAM, EXEC, VENDOR |
| **Project roles** | `PMIS_PROJECT_MEMBERS` | Per-project capacity (PM/TEAM/APPROVER/QC/VENDOR/VIEWER) |

Create these **APEX Authorization Schemes** (Shared Components → Security →
Authorization Schemes), type *PL/SQL Function Returning Boolean*:

| Scheme name | PL/SQL |
|-------------|--------|
| `IS_ADMIN` | `return pmis_sec.is_admin;` |
| `IS_PM_OR_ADMIN` | `return pmis_sec.is_admin or pmis_sec.has_role('PM');` |
| `IS_APPROVER` | `return pmis_sec.has_role('APPROVER');` |
| `CAN_VIEW_PROJECT` | `return pmis_sec.can_view_project(:P0_PROJECT_ID)='Y';` |
| `CAN_EDIT_PROJECT` | `return pmis_sec.can_edit_project(:P0_PROJECT_ID)='Y';` |

- Put `CAN_VIEW_PROJECT` on every project-scoped page (Page → Security →
  Authorization Scheme). Users only ever see projects they belong to; ADMIN/PMO/
  EXEC see all.
- Put `CAN_EDIT_PROJECT` on create/edit buttons and on the DML processes.
- The DML APIs also call `pmis_sec.assert_can_edit` server-side as defence in
  depth (never trust the client).

Data segmentation: report regions filter with
`WHERE pmis_sec.can_view_project(project_id) = 'Y'` or, for performance on large
portfolios, join to `PMIS_PROJECT_MEMBERS` for the current user (both patterns
shown in the build guide).

---

## 6. Workflow / approval engine

All approvable artifacts share one lifecycle handled by `pmis_wf`:

```
DRAFT ──submit──► SUBMITTED ──approve──► APPROVED (locked)
                    │  ▲                    │
       request_changes │ reject             └─ Charter → project ACTIVE
                    ▼  │                       Closure → project CLOSED (archived)
                  DRAFT / REJECTED (unlocked for edit + resubmit)
```

- `pmis_wf.submit(entity_type, entity_id, project_id, approver_id, ...)`
  locks the artifact, writes a `PENDING` row to `PMIS_APPROVALS` with a
  TAT-based `due_date`, and notifies the approver.
- `pmis_wf.approve / reject / request_changes(approval_id, ...)` record the
  decision (electronic signature: user + timestamp), sync the artifact status,
  and notify stakeholders. Multi-step (sequential) approvals are supported via
  `step_no` (e.g. Quality Plan: HoD → QC Head).
- **Special transitions**: approving a `CHARTER` sets the project `ACTIVE` and
  moves lifecycle to `PLANNING`; approving a `CLOSURE` sets it `CLOSED` and
  read-only. Deliverable acceptance reuses the same engine (`DELIVERABLE`).

Supported `entity_type`s: `CHARTER, BUSINESS_CASE, PMP, QPLAN, CR, CLOSURE,
SIGNOFF, DELIVERABLE`.

---

## 7. Notifications & escalations

- **Queue**: every event calls `pmis_notify.enqueue(...)` writing to
  `PMIS_NOTIFICATIONS` (channel EMAIL / INAPP / BOTH). In-app items surface in
  the Notification Centre; email items are flushed by `PMIS_MAIL_JOB` every
  5 minutes via `APEX_MAIL` (job attaches an APEX session so mail context works).
- **Escalation matrix** (`PMIS_ESCALATION_MATRIX`, admin editable): per
  `entity_type` a TAT (days), reminder cadence, max reminders, and escalation
  target. `PMIS_ESCALATION_JOB` runs daily 07:00:
  1. reminds approvers of overdue pending items (up to `max_reminders`),
  2. escalates to one level up (sponsor dept HoD) after that,
  3. reminds owners of overdue meeting actions and high-priority issues,
  4. recomputes project health (RAG, % complete) for all active projects.
- **User preference**: `PMIS_USERS.notify_pref` (IMMEDIATE/DIGEST) — critical
  alerts always send immediately.

All triggers that create work (task assignment, issue logged, deliverable ready,
action item) enqueue automatically (see `15_triggers.sql`), so no page code is
needed for the routine notifications.

---

## 8. Integration readiness (phased, out-of-scope for v1)

The schema is deliberately self-contained but hook-ready:
- **ERP (budget/actuals)**: `PMIS_BUDGET_LINES.actual_cost` is the sync target;
  build an ORDS REST POST or a DB link procedure to refresh it. `estimated_budget`
  / `high_level_scope` are marked *auto vis-à-vis scorecard* — wire to the
  Budget-to-Pay system referenced in the scope doc.
- **HR/AD**: `pmis_sec.sync_current_user` + an optional nightly AD-sync job can
  populate `PMIS_USERS` / departments.
- **Document management**: `PMIS_ATTACHMENTS` stores BLOBs now; swap to a
  SharePoint link column later without schema disruption.
- **Email/Calendar**: `APEX_MAIL` today; add ICS attachments for meeting invites.
- **REST**: expose read models (the `PMIS_VW_*` views) via ORDS for BI tools.

Because pages call only the PL/SQL API layer, these integrations are added inside
packages without touching the UI.

---

## 9. Security & compliance checklist

- HTTPS enforced at ORDS/reverse proxy; APEX session timeout (Shared Components →
  Security Attributes → Session Timeout, e.g. 30 min idle).
- RBAC on every page/process (§5); DML APIs assert authorization server-side.
- Full audit trail (`PMIS_AUDIT_TRAIL`) + activity feed; approvals timestamped.
- Attachments carry `is_confidential`; gate download with `can_view_project`.
- Deep links in emails require login (APEX auth) before the page renders.
- Backups: standard RMAN of the PDB; the schema holds all project records.
- Mobile: responsive Universal Theme; enable APEX **Session Sharing off** and
  consider MFA at the IdP for remote access.

---

## 10. Testing & verification

Smoke test after install:
```sql
-- objects valid?
SELECT object_name, object_type FROM user_objects WHERE status <> 'VALID';

-- create a project + charter through the API
DECLARE v_p NUMBER; v_c NUMBER; BEGIN
  pmis_biz.create_project(
    p_project_name=>'Test Retail Outlet – Clifton',
    p_project_type=>'CONSTRUCTION', p_sponsor_dept=>1, p_indenting_dept=>1,
    p_pm_user_id=>1, p_approver_id=>1, p_est_budget=>25000000,
    p_planned_start=>SYSDATE, p_planned_finish=>SYSDATE+180,
    o_project_id=>v_p, o_charter_id=>v_c);
  DBMS_OUTPUT.PUT_LINE('project '||v_p||' charter '||v_c);
END;
/

-- submit the charter for approval (routes to project approver)
DECLARE v_ap NUMBER; BEGIN
  pmis_wf.submit('CHARTER', <charter_id>, <project_id>, <approver_user_id>);
END;
/

-- flush notifications manually (instead of waiting for the job)
BEGIN pmis_notify.send_pending; END;
/
```
Then exercise the approval from the approver's login and confirm the project
flips to `ACTIVE`.

---

## 11. Data dictionary (quick reference)

| Domain | Tables |
|--------|--------|
| RBAC/core | `PMIS_USERS, PMIS_ROLES, PMIS_USER_ROLES, PMIS_PROJECTS, PMIS_PROJECT_MEMBERS, PMIS_DEPARTMENTS` |
| Reference | `PMIS_REF_DOMAINS, PMIS_REF_CODES, PMIS_TEMPLATES, PMIS_ESCALATION_MATRIX, PMIS_CODE_COUNTERS` |
| Initiation | `PMIS_CHARTERS, PMIS_BUSINESS_CASES, PMIS_STAKEHOLDERS` |
| Planning | `PMIS_PMP, PMIS_SCOPE_STATEMENTS, PMIS_WBS, PMIS_TASKS, PMIS_TASK_DEPENDENCIES, PMIS_TASK_RESOURCES, PMIS_BUDGETS, PMIS_BUDGET_LINES, PMIS_QUALITY_PLANS, PMIS_QUALITY_CRITERIA, PMIS_RESOURCE_HR, PMIS_RESOURCE_EQUIPMENT, PMIS_RISKS, PMIS_COMM_PLAN` |
| Execution | `PMIS_STATUS_REPORTS, PMIS_MEETINGS, PMIS_MEETING_ACTIONS, PMIS_CHANGE_REQUESTS, PMIS_ISSUES, PMIS_DELIVERABLES` |
| Monitoring | `PMIS_PERFORMANCE_REPORTS, PMIS_AUDITS, PMIS_CORRECTIVE_ACTIONS` |
| Closure | `PMIS_CLOSURE_REPORTS, PMIS_LESSONS_LEARNED, PMIS_SIGNOFFS, PMIS_SIGNOFF_SIGNATORIES` |
| Framework | `PMIS_APPROVALS, PMIS_NOTIFICATIONS, PMIS_ATTACHMENTS, PMIS_AUDIT_TRAIL, PMIS_ACTIVITY_FEED` |

Proceed to **[`01_APEX_Build_Guide.md`](01_APEX_Build_Guide.md)** for the
page-by-page application build.
