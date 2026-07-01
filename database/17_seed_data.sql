--------------------------------------------------------------------------------
-- 17_seed_data.sql
-- Reference/seed data: LOV domains + codes, roles, escalation matrix, a demo
-- department set, project templates, and a bootstrap admin user.
-- Safe to re-run (uses MERGE / existence guards where practical).
--------------------------------------------------------------------------------
SET DEFINE OFF

--------------------------------------------------------------------------------
-- Reference domains
--------------------------------------------------------------------------------
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('PROJECT_TYPE','Project Type','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('PROJECT_ROLE','Project Role','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('STK_TYPE','Stakeholder Type','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('IMPACT_LEVEL','Impact Level','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('SUPPORT_LEVEL','Support Level','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('PROBABILITY','Probability','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('RISK_CATEGORY','Risk Category','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('ISSUE_TYPE','Issue Type','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('PRIORITY','Priority','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('COST_CATEGORY','Cost Category','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('COMM_FREQUENCY','Communication Frequency','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('COMM_MEDIUM','Communication Medium','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('AUDIT_TYPE','Audit Type','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('LESSON_AREA','Lesson Area','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('RAG','RAG Status','Y');
INSERT INTO pmis_ref_domains (domain_code, domain_name, is_system) VALUES ('SOURCE_TYPE','Resource Source','Y');

--------------------------------------------------------------------------------
-- Reference codes
--------------------------------------------------------------------------------
-- Project types
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('PROJECT_TYPE','CONSTRUCTION','Construction / Retail Outlet',10);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('PROJECT_TYPE','FACILITY','Facilities / Infrastructure',20);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('PROJECT_TYPE','CONSULTANCY','Consultancy / Service',30);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('PROJECT_TYPE','IT','IT / Systems',40);

-- Project roles
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('PROJECT_ROLE','PM','Project Manager',10);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('PROJECT_ROLE','TEAM','Team Member',20);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('PROJECT_ROLE','APPROVER','Approver (DGM/HoD)',30);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('PROJECT_ROLE','QC','Quality Controller',40);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('PROJECT_ROLE','VENDOR','Contractor / Vendor',50);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('PROJECT_ROLE','VIEWER','Viewer / Executive',60);

-- Stakeholder types
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('STK_TYPE','INTERNAL','Internal',10);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('STK_TYPE','EXTERNAL','External',20);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('STK_TYPE','REGULATORY','Regulatory',30);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('STK_TYPE','CUSTOMER','Customer',40);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('STK_TYPE','VENDOR','Vendor',50);

-- Impact level (extra_1 = weight)
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order,extra_1) VALUES ('IMPACT_LEVEL','LOW','Low',10,'1');
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order,extra_1) VALUES ('IMPACT_LEVEL','MED','Medium',20,'3');
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order,extra_1) VALUES ('IMPACT_LEVEL','HIGH','High',30,'5');

-- Support level
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('SUPPORT_LEVEL','SUPPORTIVE','Supportive',10);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('SUPPORT_LEVEL','NEUTRAL','Neutral',20);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('SUPPORT_LEVEL','RESISTANT','Resistant',30);

-- Probability (extra_1 = weight)
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order,extra_1) VALUES ('PROBABILITY','LOW','Low',10,'1');
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order,extra_1) VALUES ('PROBABILITY','MED','Medium',20,'3');
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order,extra_1) VALUES ('PROBABILITY','HIGH','High',30,'5');

-- Risk category
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('RISK_CATEGORY','SCHEDULE','Schedule',10);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('RISK_CATEGORY','COST','Cost',20);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('RISK_CATEGORY','TECHNICAL','Technical',30);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('RISK_CATEGORY','EXTERNAL','External',40);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('RISK_CATEGORY','SAFETY','Safety / HSE',50);

-- Issue type
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('ISSUE_TYPE','TECHNICAL','Technical',10);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('ISSUE_TYPE','LOGISTICAL','Logistical',20);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('ISSUE_TYPE','SUPPLIER','Supplier',30);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('ISSUE_TYPE','PERSONNEL','Personnel',40);

-- Priority (shared)
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order,extra_2) VALUES ('PRIORITY','HIGH','High',10,'#d9534f');
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order,extra_2) VALUES ('PRIORITY','MED','Medium',20,'#f0ad4e');
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order,extra_2) VALUES ('PRIORITY','LOW','Low',30,'#5cb85c');

-- Cost category
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('COST_CATEGORY','CIVIL','Civil Works',10);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('COST_CATEGORY','EQUIPMENT','Equipment',20);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('COST_CATEGORY','LABOR','Labour',30);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('COST_CATEGORY','MATERIAL','Material',40);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('COST_CATEGORY','CONSULTANCY','Consultancy Fees',50);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('COST_CATEGORY','CONTINGENCY','Contingency',60);

-- Communication frequency / medium
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('COMM_FREQUENCY','WEEKLY','Weekly',10);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('COMM_FREQUENCY','MONTHLY','Monthly',20);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('COMM_FREQUENCY','QUARTERLY','Quarterly',30);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('COMM_MEDIUM','EMAIL','Email',10);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('COMM_MEDIUM','MEETING','Meeting',20);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('COMM_MEDIUM','PORTAL','PMIS Portal / Dashboard',30);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('COMM_MEDIUM','REPORT','Formal Report',40);

-- Audit type / lesson area / RAG / source
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('AUDIT_TYPE','QUALITY','Quality',10);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('AUDIT_TYPE','SAFETY','Safety / HSE',20);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('AUDIT_TYPE','PMO','PMO / Process',30);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('AUDIT_TYPE','FINANCIAL','Financial',40);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('LESSON_AREA','TECHNICAL','Technical',10);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('LESSON_AREA','MANAGERIAL','Managerial',20);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('LESSON_AREA','PROCESS','Process',30);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order,extra_2) VALUES ('RAG','GREEN','On Track',10,'#5cb85c');
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order,extra_2) VALUES ('RAG','AMBER','At Risk',20,'#f0ad4e');
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order,extra_2) VALUES ('RAG','RED','Off Track',30,'#d9534f');
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('SOURCE_TYPE','INTERNAL','Internal',10);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('SOURCE_TYPE','EXTERNAL','External',20);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('SOURCE_TYPE','OWNED','Owned',30);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('SOURCE_TYPE','RENTED','Rented',40);
INSERT INTO pmis_ref_codes (domain_code,code_value,display_value,sort_order) VALUES ('SOURCE_TYPE','PROCURED','Procured',50);

--------------------------------------------------------------------------------
-- Application roles
--------------------------------------------------------------------------------
INSERT INTO pmis_roles (role_code, role_name, description) VALUES ('ADMIN','Administrator','Full system governance & configuration.');
INSERT INTO pmis_roles (role_code, role_name, description) VALUES ('PMO','PMO','Portfolio oversight, all-project read + reports.');
INSERT INTO pmis_roles (role_code, role_name, description) VALUES ('PM','Project Manager','Creates/edits artifacts, owns projects.');
INSERT INTO pmis_roles (role_code, role_name, description) VALUES ('APPROVER','Approver','DGM/HoD approving authority.');
INSERT INTO pmis_roles (role_code, role_name, description) VALUES ('QC','Quality Controller','Quality plan review/approval.');
INSERT INTO pmis_roles (role_code, role_name, description) VALUES ('TEAM','Team Member','Updates tasks, logs issues.');
INSERT INTO pmis_roles (role_code, role_name, description) VALUES ('EXEC','Executive','View-only dashboards.');
INSERT INTO pmis_roles (role_code, role_name, description) VALUES ('VENDOR','Vendor','External limited access.');

--------------------------------------------------------------------------------
-- Escalation matrix (admin-editable TAT rules)
--------------------------------------------------------------------------------
INSERT INTO pmis_escalation_matrix (entity_type,tat_days,reminder_every_days,max_reminders,escalate_to_role,escalate_to_level)
VALUES ('CHARTER',5,1,3,'APPROVER',1);
INSERT INTO pmis_escalation_matrix (entity_type,tat_days,reminder_every_days,max_reminders,escalate_to_role,escalate_to_level)
VALUES ('BUSINESS_CASE',5,1,3,'APPROVER',1);
INSERT INTO pmis_escalation_matrix (entity_type,tat_days,reminder_every_days,max_reminders,escalate_to_role,escalate_to_level)
VALUES ('PMP',5,1,3,'APPROVER',1);
INSERT INTO pmis_escalation_matrix (entity_type,tat_days,reminder_every_days,max_reminders,escalate_to_role,escalate_to_level)
VALUES ('QPLAN',5,1,3,'QC',1);
INSERT INTO pmis_escalation_matrix (entity_type,tat_days,reminder_every_days,max_reminders,escalate_to_role,escalate_to_level)
VALUES ('CR',5,1,3,'APPROVER',1);
INSERT INTO pmis_escalation_matrix (entity_type,tat_days,reminder_every_days,max_reminders,escalate_to_role,escalate_to_level)
VALUES ('DELIVERABLE',3,1,2,'APPROVER',1);
INSERT INTO pmis_escalation_matrix (entity_type,tat_days,reminder_every_days,max_reminders,escalate_to_role,escalate_to_level)
VALUES ('CLOSURE',5,1,3,'APPROVER',1);
INSERT INTO pmis_escalation_matrix (entity_type,tat_days,reminder_every_days,max_reminders,escalate_to_role,escalate_to_level)
VALUES ('SIGNOFF',5,1,3,'APPROVER',1);

--------------------------------------------------------------------------------
-- Demo departments
--------------------------------------------------------------------------------
INSERT INTO pmis_departments (dept_code, dept_name) VALUES ('RETAIL','Retail Construction');
INSERT INTO pmis_departments (dept_code, dept_name) VALUES ('FACIL','Facilities & Infrastructure');
INSERT INTO pmis_departments (dept_code, dept_name) VALUES ('IT','Information Technology');
INSERT INTO pmis_departments (dept_code, dept_name) VALUES ('QA','Quality Assurance');
INSERT INTO pmis_departments (dept_code, dept_name) VALUES ('PMO','Project Management Office');

--------------------------------------------------------------------------------
-- Bootstrap admin user (replace with real AD username before go-live)
--------------------------------------------------------------------------------
INSERT INTO pmis_users (username, full_name, email, dept_id, designation, is_active)
SELECT 'ADMIN', 'PMIS Administrator', 'pmis.admin@pso.com.pk', d.dept_id, 'System Admin', 'Y'
  FROM pmis_departments d WHERE d.dept_code = 'PMO';

INSERT INTO pmis_user_roles (user_id, role_id)
SELECT u.user_id, r.role_id
  FROM pmis_users u, pmis_roles r
 WHERE u.username = 'ADMIN' AND r.role_code IN ('ADMIN','PMO');

--------------------------------------------------------------------------------
-- Project templates
--------------------------------------------------------------------------------
INSERT INTO pmis_templates (template_code, template_name, description, config_json)
VALUES ('CONSTRUCTION','Construction Project',
        'Full artifact set incl. HSE audits and BoQ budgeting.',
        '{"artifacts":["CHARTER","BUSINESS_CASE","STAKEHOLDER","PMP","SCOPE","WBS","SCHEDULE","BUDGET","QUALITY","RESOURCE","RISK","COMM","STATUS","MEETING","CR","ISSUE","DELIVERABLE","PERF","AUDIT","CAP","CLOSURE","LESSONS","SIGNOFF"]}');
INSERT INTO pmis_templates (template_code, template_name, description, config_json)
VALUES ('CONSULTANCY','Consultancy Project',
        'Lean artifact set for service/consultancy engagements.',
        '{"artifacts":["CHARTER","BUSINESS_CASE","STAKEHOLDER","PMP","SCOPE","SCHEDULE","BUDGET","RISK","COMM","STATUS","MEETING","CR","ISSUE","DELIVERABLE","CLOSURE","LESSONS","SIGNOFF"]}');

COMMIT;

PROMPT PMIS seed/reference data loaded.
