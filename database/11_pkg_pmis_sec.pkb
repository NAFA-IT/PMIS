--------------------------------------------------------------------------------
-- PMIS_SEC body
--------------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY pmis_sec AS

  FUNCTION has_role (p_role_code IN VARCHAR2) RETURN BOOLEAN IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt
      FROM pmis_user_roles ur
      JOIN pmis_roles r ON r.role_id = ur.role_id
     WHERE ur.user_id = pmis_util.current_user_id
       AND r.role_code = UPPER(p_role_code)
       AND r.is_active = 'Y';
    RETURN v_cnt > 0;
  END has_role;

  FUNCTION has_role_yn (p_role_code IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE WHEN has_role(p_role_code) THEN 'Y' ELSE 'N' END;
  END has_role_yn;

  FUNCTION is_admin RETURN BOOLEAN IS
  BEGIN
    RETURN has_role('ADMIN') OR has_role('PMO');
  END is_admin;

  FUNCTION is_project_member (p_project_id IN NUMBER,
                              p_user_id    IN NUMBER DEFAULT NULL) RETURN BOOLEAN IS
    v_cnt NUMBER;
    v_uid NUMBER := NVL(p_user_id, pmis_util.current_user_id);
  BEGIN
    SELECT COUNT(*) INTO v_cnt
      FROM pmis_project_members
     WHERE project_id = p_project_id
       AND user_id    = v_uid
       AND is_active  = 'Y';
    RETURN v_cnt > 0;
  END is_project_member;

  FUNCTION has_project_role (p_project_id IN NUMBER,
                             p_role_code  IN VARCHAR2,
                             p_user_id    IN NUMBER DEFAULT NULL) RETURN BOOLEAN IS
    v_cnt NUMBER;
    v_uid NUMBER := NVL(p_user_id, pmis_util.current_user_id);
  BEGIN
    SELECT COUNT(*) INTO v_cnt
      FROM pmis_project_members
     WHERE project_id   = p_project_id
       AND user_id      = v_uid
       AND project_role = UPPER(p_role_code)
       AND is_active    = 'Y';
    RETURN v_cnt > 0;
  END has_project_role;

  FUNCTION is_project_pm (p_project_id IN NUMBER) RETURN VARCHAR2 IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt
      FROM pmis_projects
     WHERE project_id = p_project_id
       AND pm_user_id = pmis_util.current_user_id;
    RETURN CASE WHEN v_cnt > 0 THEN 'Y' ELSE 'N' END;
  END is_project_pm;

  FUNCTION can_view_project (p_project_id IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF is_admin OR has_role('EXEC') THEN
      RETURN 'Y';
    END IF;
    IF is_project_member(p_project_id) THEN
      RETURN 'Y';
    END IF;
    -- PM / approver references on the project row also grant view.
    FOR r IN (SELECT 1 FROM pmis_projects
               WHERE project_id = p_project_id
                 AND pmis_util.current_user_id IN (pm_user_id, approver_user_id,
                                                   qc_user_id)) LOOP
      RETURN 'Y';
    END LOOP;
    RETURN 'N';
  END can_view_project;

  FUNCTION can_edit_project (p_project_id IN NUMBER) RETURN VARCHAR2 IS
    v_locked CHAR(1);
  BEGIN
    BEGIN
      SELECT is_locked INTO v_locked FROM pmis_projects WHERE project_id = p_project_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      -- New project not yet persisted: allow (charter creation path).
      RETURN 'Y';
    END;
    IF v_locked = 'Y' AND NOT is_admin THEN
      RETURN 'N';   -- archived/closed projects are read-only
    END IF;
    IF is_admin THEN RETURN 'Y'; END IF;
    IF is_project_pm(p_project_id) = 'Y' THEN RETURN 'Y'; END IF;
    IF has_project_role(p_project_id, 'PM') THEN RETURN 'Y'; END IF;
    RETURN 'N';
  END can_edit_project;

  PROCEDURE assert_can_edit (p_project_id IN NUMBER) IS
  BEGIN
    IF can_edit_project(p_project_id) <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20401,
        'You are not authorized to modify this project artifact.');
    END IF;
  END assert_can_edit;

  PROCEDURE sync_current_user (p_full_name IN VARCHAR2 DEFAULT NULL,
                               p_email     IN VARCHAR2 DEFAULT NULL) IS
    v_name VARCHAR2(200) := pmis_util.current_username;
    v_id   NUMBER;
  BEGIN
    v_id := pmis_util.user_id_by_name(v_name);
    IF v_id IS NULL THEN
      INSERT INTO pmis_users (username, full_name, email, is_active, last_login)
      VALUES (v_name,
              NVL(p_full_name, INITCAP(REPLACE(v_name,'.',' '))),
              NVL(p_email, LOWER(v_name) || '@pso.com.pk'),
              'Y', SYSTIMESTAMP);
    ELSE
      UPDATE pmis_users
         SET last_login = SYSTIMESTAMP,
             full_name  = NVL(p_full_name, full_name),
             email      = NVL(p_email, email)
       WHERE user_id = v_id;
    END IF;
    COMMIT;
  END sync_current_user;

END pmis_sec;
/
