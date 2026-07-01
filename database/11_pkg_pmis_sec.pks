--------------------------------------------------------------------------------
-- PMIS_SEC : Role-Based Access Control (RBAC)
-- Central authorization API. APEX Authorization Schemes and page/process
-- conditions call these functions so security lives in one place.
--------------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pmis_sec AS

  -- Does the current user hold a GLOBAL role (ADMIN, PMO, PM, APPROVER, QC, EXEC)?
  FUNCTION has_role (p_role_code IN VARCHAR2) RETURN BOOLEAN;
  -- Char version for APEX Authorization Scheme "Function returning boolean" via 'Y'/'N'
  FUNCTION has_role_yn (p_role_code IN VARCHAR2) RETURN VARCHAR2;

  -- Is the current user an administrator or PMO (global oversight)?
  FUNCTION is_admin RETURN BOOLEAN;

  -- Is a given user (default current) a member of a project (any project role)?
  FUNCTION is_project_member (p_project_id IN NUMBER,
                              p_user_id    IN NUMBER DEFAULT NULL) RETURN BOOLEAN;

  -- Does the current user hold a specific PROJECT role on a project?
  FUNCTION has_project_role (p_project_id IN NUMBER,
                             p_role_code  IN VARCHAR2,
                             p_user_id    IN NUMBER DEFAULT NULL) RETURN BOOLEAN;

  -- Is the current user the Project Manager (owner) of a project?
  FUNCTION is_project_pm (p_project_id IN NUMBER) RETURN VARCHAR2;   -- 'Y'/'N'

  -- Can the current user VIEW a project? (member, PM, approver, PMO/admin, exec)
  FUNCTION can_view_project (p_project_id IN NUMBER) RETURN VARCHAR2; -- 'Y'/'N'

  -- Can the current user EDIT planning artifacts on a project?
  -- (PM or Admin, and the project/artifact is not locked)
  FUNCTION can_edit_project (p_project_id IN NUMBER) RETURN VARCHAR2; -- 'Y'/'N'

  -- Guard used inside DML APIs: raise -20401 if not authorized to edit.
  PROCEDURE assert_can_edit (p_project_id IN NUMBER);

  -- Register/refresh the current AD user in PMIS_USERS at login (Post-Auth hook).
  PROCEDURE sync_current_user (p_full_name IN VARCHAR2 DEFAULT NULL,
                               p_email     IN VARCHAR2 DEFAULT NULL);

END pmis_sec;
/
