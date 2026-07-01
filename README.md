# PSO PMIS — Project Management Information System

A complete **Oracle APEX 24.2 / Oracle Database 19c** implementation of the
Project Management Information System described in the PSO *Functional Scope
Document*, covering the full project lifecycle — **Initiation → Planning →
Execution → Monitoring & Controlling → Closure** — with workflow-based approvals,
notifications & escalations, dashboards, and reporting.

## What's in here

| Path | Contents |
|------|----------|
| [`docs/00_PMIS_Developer_Guide.md`](docs/00_PMIS_Developer_Guide.md) | Architecture, install order, security/RBAC, workflow, notifications, integration, testing. **Start here.** |
| [`docs/01_APEX_Build_Guide.md`](docs/01_APEX_Build_Guide.md) | Page-by-page APEX build with all region SQL, PL/SQL processes, validations and dynamic actions. |
| `database/` | Numbered install scripts: schema, ~45 tables, views, 5 PL/SQL packages, triggers, DBMS_SCHEDULER jobs, seed data. Run `00_install.sql`. |
| `apex/css/pmis.css` | Universal Theme custom layer (KPI cards, RAG badges, Gantt, notifications). |
| `apex/js/pmis.js` | Client helpers: lightweight Gantt renderer, notification poller, RAG badges. |

## Quick start

```sh
# 1) Build the database objects (run as a DBA in the target PDB)
sqlplus sys/<pwd>@<PDB> as sysdba @database/00_install.sql
#    -> change the PMIS password created in 01_user_and_grants.sql

# 2) Build the APEX app by following docs/01_APEX_Build_Guide.md
#    (parsing schema = PMIS, Universal Theme). Upload apex/css + apex/js.

# 3) Wire the scheduler: edit database/16_jobs.sql (set PMIS_APP_ID) and run it.
```

See the Developer Guide for authentication (AD/SAML SSO), RBAC schemes, and the
post-import wiring checklist.

## Solution highlights
- **Thin pages, thick DB** — every mutation goes through a PL/SQL API
  (`pmis_util`, `pmis_sec`, `pmis_wf`, `pmis_notify`, `pmis_biz`).
- **Generic workflow engine** — one approve/reject/request-changes flow serves
  every approvable artifact (charter, business case, PMP, quality plan, change
  request, deliverable acceptance, closure, sign-off), with electronic signatures.
- **Automation** — notification queue flushed via `APEX_MAIL`; an admin-editable
  TAT escalation matrix drives reminders/escalations; nightly project health
  roll-up (RAG, % complete, EVM).
- **Configuration-driven** — all dropdowns come from an admin-maintained reference
  table; project templates enable multi-department/multi-type rollout.
- **Fully audited & secured** — role-based access on every page/process, immutable
  audit trail, project-level data segmentation, secure attachments.
