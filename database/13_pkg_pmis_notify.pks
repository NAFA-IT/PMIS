--------------------------------------------------------------------------------
-- PMIS_NOTIFY : notification + escalation engine
-- Enqueues in-app + email notifications, flushes the queue via APEX_MAIL, and
-- processes the escalation matrix (reminders/escalations) on a schedule.
--------------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pmis_notify AS

  g_from_address CONSTANT VARCHAR2(200) := 'pmis-noreply@pso.com.pk';

  -- Queue a notification (in-app and/or email) to a single recipient.
  PROCEDURE enqueue (p_recipient_id IN NUMBER,
                     p_notif_type   IN VARCHAR2,
                     p_subject      IN VARCHAR2,
                     p_body         IN VARCHAR2,
                     p_project_id   IN NUMBER   DEFAULT NULL,
                     p_entity_type  IN VARCHAR2 DEFAULT NULL,
                     p_entity_id    IN NUMBER   DEFAULT NULL,
                     p_deep_link    IN VARCHAR2 DEFAULT NULL,
                     p_channel      IN VARCHAR2 DEFAULT 'BOTH',
                     p_priority     IN VARCHAR2 DEFAULT 'NORMAL');

  -- Queue the same notification to every member of a project holding a role
  -- (or all active members when p_role_code is NULL).
  PROCEDURE enqueue_project (p_project_id  IN NUMBER,
                             p_notif_type  IN VARCHAR2,
                             p_subject     IN VARCHAR2,
                             p_body        IN VARCHAR2,
                             p_role_code   IN VARCHAR2 DEFAULT NULL,
                             p_entity_type IN VARCHAR2 DEFAULT NULL,
                             p_entity_id   IN NUMBER   DEFAULT NULL);

  -- Flush queued EMAIL notifications through APEX_MAIL. Called by the scheduler.
  PROCEDURE send_pending (p_batch_limit IN NUMBER DEFAULT 200);

  -- Evaluate PMIS_APPROVALS against the escalation matrix and send
  -- reminders / escalations for overdue pending approvals. Called by scheduler.
  PROCEDURE process_escalations;

  -- Mark an in-app notification as read (called from the notification centre).
  PROCEDURE mark_read (p_notification_id IN NUMBER);

END pmis_notify;
/
