--------------------------------------------------------------------------------
-- PMIS_NOTIFY body
--------------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY pmis_notify AS

  PROCEDURE enqueue (p_recipient_id IN NUMBER,
                     p_notif_type   IN VARCHAR2,
                     p_subject      IN VARCHAR2,
                     p_body         IN VARCHAR2,
                     p_project_id   IN NUMBER   DEFAULT NULL,
                     p_entity_type  IN VARCHAR2 DEFAULT NULL,
                     p_entity_id    IN NUMBER   DEFAULT NULL,
                     p_deep_link    IN VARCHAR2 DEFAULT NULL,
                     p_channel      IN VARCHAR2 DEFAULT 'BOTH',
                     p_priority     IN VARCHAR2 DEFAULT 'NORMAL') IS
  BEGIN
    IF p_recipient_id IS NULL THEN RETURN; END IF;
    INSERT INTO pmis_notifications
      (project_id, recipient_id, channel, notif_type, entity_type, entity_id,
       subject, body, deep_link, priority, status)
    VALUES
      (p_project_id, p_recipient_id, p_channel, p_notif_type, p_entity_type,
       p_entity_id, p_subject, p_body, p_deep_link, p_priority, 'QUEUED');
  END enqueue;

  PROCEDURE enqueue_project (p_project_id  IN NUMBER,
                             p_notif_type  IN VARCHAR2,
                             p_subject     IN VARCHAR2,
                             p_body        IN VARCHAR2,
                             p_role_code   IN VARCHAR2 DEFAULT NULL,
                             p_entity_type IN VARCHAR2 DEFAULT NULL,
                             p_entity_id   IN NUMBER   DEFAULT NULL) IS
  BEGIN
    FOR r IN (SELECT DISTINCT pm.user_id
                FROM pmis_project_members pm
               WHERE pm.project_id = p_project_id
                 AND pm.is_active = 'Y'
                 AND (p_role_code IS NULL OR pm.project_role = UPPER(p_role_code))) LOOP
      enqueue(p_recipient_id => r.user_id,
              p_notif_type   => p_notif_type,
              p_subject      => p_subject,
              p_body         => p_body,
              p_project_id   => p_project_id,
              p_entity_type  => p_entity_type,
              p_entity_id    => p_entity_id);
    END LOOP;
  END enqueue_project;

  PROCEDURE send_pending (p_batch_limit IN NUMBER DEFAULT 200) IS
    v_email pmis_users.email%TYPE;
    v_html  VARCHAR2(32767);
  BEGIN
    FOR n IN (SELECT nt.notification_id, nt.recipient_id, nt.subject, nt.body,
                     nt.deep_link
                FROM pmis_notifications nt
               WHERE nt.status = 'QUEUED'
                 AND nt.channel IN ('EMAIL','BOTH')
               ORDER BY nt.queued_date
               FETCH FIRST p_batch_limit ROWS ONLY) LOOP
      BEGIN
        v_email := pmis_util.user_email(n.recipient_id);
        IF v_email IS NULL THEN
          UPDATE pmis_notifications
             SET status = 'FAILED', error_msg = 'No email address', sent_date = SYSTIMESTAMP
           WHERE notification_id = n.notification_id;
        ELSE
          v_html := '<div style="font-family:Segoe UI,Arial,sans-serif">'
                 || '<p>' || REPLACE(n.body, CHR(10), '<br>') || '</p>'
                 || CASE WHEN n.deep_link IS NOT NULL THEN
                      '<p><a href="' || n.deep_link || '" '
                      || 'style="background:#0b5cab;color:#fff;padding:8px 14px;'
                      || 'text-decoration:none;border-radius:4px">Open in PMIS</a></p>'
                    ELSE '' END
                 || '<hr><small>This is an automated message from PSO PMIS.</small></div>';
          -- APEX_MAIL requires an APEX session context; the scheduler job wraps
          -- this call inside apex_session.create_session (see 16_jobs.sql).
          APEX_MAIL.SEND(p_to        => v_email,
                         p_from      => g_from_address,
                         p_subj      => n.subject,
                         p_body      => n.body,
                         p_body_html => v_html);
          UPDATE pmis_notifications
             SET status = 'SENT', sent_date = SYSTIMESTAMP
           WHERE notification_id = n.notification_id;
        END IF;
      EXCEPTION
        WHEN OTHERS THEN
          UPDATE pmis_notifications
             SET status = 'FAILED',
                 error_msg = SUBSTR(SQLERRM,1,2000),
                 sent_date = SYSTIMESTAMP
           WHERE notification_id = n.notification_id;
      END;
    END LOOP;
    -- Push the SMTP queue.
    BEGIN APEX_MAIL.PUSH_QUEUE; EXCEPTION WHEN OTHERS THEN NULL; END;
    COMMIT;
  END send_pending;

  PROCEDURE process_escalations IS
    v_rule   pmis_escalation_matrix%ROWTYPE;
    v_boss   NUMBER;
  BEGIN
    -- Walk every PENDING approval and apply its matching TAT rule.
    FOR a IN (SELECT ap.*, p.project_name, p.approver_user_id, p.pm_user_id,
                     p.sponsor_dept_id
                FROM pmis_approvals ap
                JOIN pmis_projects p ON p.project_id = ap.project_id
               WHERE ap.action = 'PENDING') LOOP

      -- Resolve the matrix rule (specific priority row first, then generic).
      BEGIN
        SELECT * INTO v_rule
          FROM pmis_escalation_matrix
         WHERE entity_type = a.entity_type
           AND is_active = 'Y'
           AND priority IS NULL
         FETCH FIRST 1 ROWS ONLY;
      EXCEPTION WHEN NO_DATA_FOUND THEN
        CONTINUE;   -- no rule configured for this entity type
      END;

      -- Overdue? Send reminder or escalate depending on reminder_count.
      IF a.due_date IS NOT NULL AND TRUNC(SYSDATE) >= a.due_date THEN
        IF a.reminder_count < v_rule.max_reminders THEN
          enqueue(p_recipient_id => a.approver_id,
                  p_notif_type   => 'REMINDER',
                  p_subject      => 'Reminder: approval pending - ' || a.entity_type,
                  p_body         => 'An approval for ' || a.entity_type ||
                                    ' on project "' || a.project_name ||
                                    '" is overdue. Please action it in PMIS.',
                  p_project_id   => a.project_id,
                  p_entity_type  => a.entity_type,
                  p_entity_id    => a.entity_id,
                  p_priority     => 'HIGH');
          UPDATE pmis_approvals
             SET reminder_count = reminder_count + 1
           WHERE approval_id = a.approval_id;
        ELSIF a.escalated_yn = 'N' THEN
          -- Escalate one level up: department HOD of the sponsor department.
          SELECT hod_user_id INTO v_boss
            FROM pmis_departments WHERE dept_id = a.sponsor_dept_id;
          v_boss := NVL(v_boss, a.pm_user_id);
          enqueue(p_recipient_id => v_boss,
                  p_notif_type   => 'ESCALATION',
                  p_subject      => 'ESCALATION: approval overdue - ' || a.entity_type,
                  p_body         => 'The approval for ' || a.entity_type ||
                                    ' on project "' || a.project_name ||
                                    '" has breached its TAT and remains pending. '||
                                    'Escalated for your attention.',
                  p_project_id   => a.project_id,
                  p_entity_type  => a.entity_type,
                  p_entity_id    => a.entity_id,
                  p_priority     => 'HIGH');
          UPDATE pmis_approvals SET escalated_yn = 'Y' WHERE approval_id = a.approval_id;
        END IF;
      END IF;
    END LOOP;

    -- Overdue meeting action items -> remind owner + CC PM.
    FOR ma IN (SELECT m.action_id, m.project_id, m.responsible_id, m.action_desc,
                      p.pm_user_id
                 FROM pmis_meeting_actions m
                 JOIN pmis_projects p ON p.project_id = m.project_id
                WHERE m.status = 'OPEN'
                  AND m.due_date IS NOT NULL
                  AND m.due_date < TRUNC(SYSDATE)) LOOP
      enqueue(ma.responsible_id, 'REMINDER',
              'Overdue action item',
              'Action item is overdue: ' || ma.action_desc,
              ma.project_id, 'MEETING_ACTION', ma.action_id, NULL, 'BOTH', 'HIGH');
    END LOOP;

    -- Overdue high-priority issues -> escalate.
    FOR iss IN (SELECT i.issue_id, i.project_id, i.issue_owner_id, i.issue_code,
                       p.pm_user_id
                  FROM pmis_issues i
                  JOIN pmis_projects p ON p.project_id = i.project_id
                 WHERE i.status NOT IN ('RESOLVED','CLOSED')
                   AND i.priority = 'HIGH'
                   AND i.date_identified < TRUNC(SYSDATE) - 3) LOOP
      enqueue(NVL(iss.issue_owner_id, iss.pm_user_id), 'ESCALATION',
              'High-priority issue open too long: ' || iss.issue_code,
              'Issue ' || iss.issue_code || ' is high priority and still open. '
              || 'Please expedite resolution.',
              iss.project_id, 'ISSUE', iss.issue_id, NULL, 'BOTH', 'HIGH');
    END LOOP;

    COMMIT;
  END process_escalations;

  PROCEDURE mark_read (p_notification_id IN NUMBER) IS
  BEGIN
    UPDATE pmis_notifications
       SET is_read = 'Y', status = 'READ', read_date = SYSTIMESTAMP
     WHERE notification_id = p_notification_id
       AND recipient_id = pmis_util.current_user_id;
  END mark_read;

END pmis_notify;
/
