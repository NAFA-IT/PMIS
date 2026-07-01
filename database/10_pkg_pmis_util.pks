--------------------------------------------------------------------------------
-- PMIS_UTIL : cross-cutting utility helpers
-- Session context, business-code generation, reference LOVs, audit/activity logs.
--------------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pmis_util AS

  -- Return the internal user_id for the current APEX/DB user (auto-provisions row
  -- if the authenticated user does not yet exist in PMIS_USERS).
  FUNCTION current_user_id RETURN NUMBER;

  -- Convenience: the login name of the current user.
  FUNCTION current_username RETURN VARCHAR2;

  -- Resolve a user_id from a username (NULL if unknown).
  FUNCTION user_id_by_name (p_username IN VARCHAR2) RETURN NUMBER;

  -- Email address of a user.
  FUNCTION user_email (p_user_id IN NUMBER) RETURN VARCHAR2;
  FUNCTION user_name  (p_user_id IN NUMBER) RETURN VARCHAR2;

  -- Generate the next zero-padded business code for a scope, e.g.
  --   next_code('RISK', 123, 'R-', 3)  -> 'R-001'
  FUNCTION next_code (p_domain   IN VARCHAR2,
                      p_scope_id IN NUMBER,
                      p_prefix   IN VARCHAR2,
                      p_width    IN NUMBER DEFAULT 3) RETURN VARCHAR2;

  -- Generate a new project code, e.g. PRJ-2026-0001
  FUNCTION next_project_code RETURN VARCHAR2;

  -- Reference-code display value lookup.
  FUNCTION ref_display (p_domain IN VARCHAR2, p_code IN VARCHAR2) RETURN VARCHAR2;

  -- Numeric weight stored in extra_1 for a reference code (probability/impact).
  FUNCTION ref_weight (p_domain IN VARCHAR2, p_code IN VARCHAR2) RETURN NUMBER;

  -- Write a row to the audit trail.
  PROCEDURE log_audit (p_project_id  IN NUMBER,
                       p_entity_type IN VARCHAR2,
                       p_entity_id   IN NUMBER,
                       p_action      IN VARCHAR2,
                       p_column      IN VARCHAR2 DEFAULT NULL,
                       p_old         IN VARCHAR2 DEFAULT NULL,
                       p_new         IN VARCHAR2 DEFAULT NULL);

  -- Push a message onto the project activity feed.
  PROCEDURE log_activity (p_project_id   IN NUMBER,
                          p_activity_type IN VARCHAR2,
                          p_message      IN VARCHAR2,
                          p_entity_type  IN VARCHAR2 DEFAULT NULL,
                          p_entity_id    IN NUMBER   DEFAULT NULL);

  -- Build a deep link to an APEX page for a given entity (best-effort).
  FUNCTION deep_link (p_app_page IN VARCHAR2,
                      p_item     IN VARCHAR2,
                      p_value    IN VARCHAR2) RETURN VARCHAR2;

END pmis_util;
/
