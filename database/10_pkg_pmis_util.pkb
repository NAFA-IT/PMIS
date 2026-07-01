--------------------------------------------------------------------------------
-- PMIS_UTIL body
--------------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY pmis_util AS

  FUNCTION current_username RETURN VARCHAR2 IS
    v_user VARCHAR2(200);
  BEGIN
    -- APEX session first, then DB session, then OS user.
    v_user := NVL(SYS_CONTEXT('APEX$SESSION','APP_USER'),
                  NVL(SYS_CONTEXT('USERENV','SESSION_USER'), USER));
    RETURN UPPER(v_user);
  END current_username;

  FUNCTION user_id_by_name (p_username IN VARCHAR2) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    SELECT user_id INTO v_id
      FROM pmis_users
     WHERE username = UPPER(p_username);
    RETURN v_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END user_id_by_name;

  -- Autonomous provisioning so current_user_id stays callable from SQL
  -- (report WHERE clauses via pmis_sec.*) without raising ORA-14551.
  FUNCTION provision_user (p_name IN VARCHAR2) RETURN NUMBER IS
    PRAGMA AUTONOMOUS_TRANSACTION;
    v_id NUMBER;
  BEGIN
    INSERT INTO pmis_users (username, full_name, email, is_active)
    VALUES (p_name, INITCAP(REPLACE(p_name,'.',' ')),
            LOWER(p_name) || '@pso.com.pk', 'Y')
    RETURNING user_id INTO v_id;
    COMMIT;
    RETURN v_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      ROLLBACK;
      RETURN user_id_by_name(p_name);
  END provision_user;

  FUNCTION current_user_id RETURN NUMBER IS
    v_id   NUMBER;
    v_name VARCHAR2(200) := current_username;
  BEGIN
    v_id := user_id_by_name(v_name);
    IF v_id IS NULL THEN
      v_id := provision_user(v_name);
    END IF;
    RETURN v_id;
  END current_user_id;

  FUNCTION user_email (p_user_id IN NUMBER) RETURN VARCHAR2 IS
    v_email VARCHAR2(200);
  BEGIN
    SELECT email INTO v_email FROM pmis_users WHERE user_id = p_user_id;
    RETURN v_email;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN NULL;
  END user_email;

  FUNCTION user_name (p_user_id IN NUMBER) RETURN VARCHAR2 IS
    v_name VARCHAR2(200);
  BEGIN
    SELECT full_name INTO v_name FROM pmis_users WHERE user_id = p_user_id;
    RETURN v_name;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN NULL;
  END user_name;

  FUNCTION next_code (p_domain   IN VARCHAR2,
                      p_scope_id IN NUMBER,
                      p_prefix   IN VARCHAR2,
                      p_width    IN NUMBER DEFAULT 3) RETURN VARCHAR2 IS
    PRAGMA AUTONOMOUS_TRANSACTION;
    v_key  VARCHAR2(120) := p_domain || ':' || NVL(TO_CHAR(p_scope_id),'GLOBAL');
    v_val  NUMBER;
  BEGIN
    -- Serialise per-scope counter with SELECT ... FOR UPDATE; insert if absent.
    LOOP
      BEGIN
        SELECT last_value INTO v_val
          FROM pmis_code_counters
         WHERE scope_key = v_key
           FOR UPDATE;
        v_val := v_val + 1;
        UPDATE pmis_code_counters SET last_value = v_val WHERE scope_key = v_key;
        EXIT;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          BEGIN
            INSERT INTO pmis_code_counters (scope_key, last_value) VALUES (v_key, 1);
            v_val := 1;
            EXIT;
          EXCEPTION
            WHEN DUP_VAL_ON_INDEX THEN NULL; -- race: loop and lock existing row
          END;
      END;
    END LOOP;
    COMMIT;
    RETURN p_prefix || LPAD(TO_CHAR(v_val), p_width, '0');
  END next_code;

  FUNCTION next_project_code RETURN VARCHAR2 IS
    v_seq NUMBER;
  BEGIN
    v_seq := pmis_project_seq.NEXTVAL;
    RETURN 'PRJ-' || TO_CHAR(SYSDATE,'YYYY') || '-' || LPAD(v_seq, 4, '0');
  END next_project_code;

  FUNCTION ref_display (p_domain IN VARCHAR2, p_code IN VARCHAR2) RETURN VARCHAR2 IS
    v_disp VARCHAR2(200);
  BEGIN
    IF p_code IS NULL THEN RETURN NULL; END IF;
    SELECT display_value INTO v_disp
      FROM pmis_ref_codes
     WHERE domain_code = p_domain AND code_value = p_code;
    RETURN v_disp;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN p_code;
  END ref_display;

  FUNCTION ref_weight (p_domain IN VARCHAR2, p_code IN VARCHAR2) RETURN NUMBER IS
    v_wt NUMBER;
  BEGIN
    IF p_code IS NULL THEN RETURN NULL; END IF;
    SELECT TO_NUMBER(extra_1) INTO v_wt
      FROM pmis_ref_codes
     WHERE domain_code = p_domain AND code_value = p_code;
    RETURN v_wt;
  EXCEPTION WHEN OTHERS THEN RETURN NULL;
  END ref_weight;

  PROCEDURE log_audit (p_project_id  IN NUMBER,
                       p_entity_type IN VARCHAR2,
                       p_entity_id   IN NUMBER,
                       p_action      IN VARCHAR2,
                       p_column      IN VARCHAR2 DEFAULT NULL,
                       p_old         IN VARCHAR2 DEFAULT NULL,
                       p_new         IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    INSERT INTO pmis_audit_trail
      (project_id, entity_type, entity_id, action_type, column_name, old_value, new_value)
    VALUES
      (p_project_id, p_entity_type, p_entity_id, p_action, p_column,
       SUBSTR(p_old,1,4000), SUBSTR(p_new,1,4000));
  END log_audit;

  PROCEDURE log_activity (p_project_id   IN NUMBER,
                          p_activity_type IN VARCHAR2,
                          p_message      IN VARCHAR2,
                          p_entity_type  IN VARCHAR2 DEFAULT NULL,
                          p_entity_id    IN NUMBER   DEFAULT NULL) IS
  BEGIN
    INSERT INTO pmis_activity_feed
      (project_id, actor_id, activity_type, message, entity_type, entity_id)
    VALUES
      (p_project_id, current_user_id, p_activity_type, SUBSTR(p_message,1,1000),
       p_entity_type, p_entity_id);
  END log_activity;

  FUNCTION deep_link (p_app_page IN VARCHAR2,
                      p_item     IN VARCHAR2,
                      p_value    IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    -- f?p=APP:PAGE:SESSION::NO::ITEM:VALUE ; APP/SESSION resolved by APEX at click.
    RETURN 'f?p=&APP_ID.:' || p_app_page || ':&APP_SESSION.::NO::' ||
           p_item || ':' || p_value;
  END deep_link;

END pmis_util;
/
