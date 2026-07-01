--------------------------------------------------------------------------------
-- PMIS_WF body
--------------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY pmis_wf AS

  --------------------------------------------------------------------------
  -- Private: set an artifact's status column and lock flag. Keeps the
  -- entity-specific SQL in one place so the public API stays generic.
  --------------------------------------------------------------------------
  PROCEDURE set_artifact_state (p_entity_type IN VARCHAR2,
                                p_entity_id   IN NUMBER,
                                p_status      IN VARCHAR2,
                                p_lock        IN CHAR,
                                p_actor       IN NUMBER,
                                p_reason      IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    CASE p_entity_type
      WHEN 'CHARTER' THEN
        UPDATE pmis_charters
           SET status = p_status,
               is_locked = p_lock,
               approved_by   = CASE WHEN p_status='APPROVED' THEN p_actor ELSE approved_by END,
               approved_date = CASE WHEN p_status='APPROVED' THEN SYSTIMESTAMP ELSE approved_date END,
               reject_reason = CASE WHEN p_status='REJECTED' THEN p_reason ELSE reject_reason END,
               submitted_by  = CASE WHEN p_status='SUBMITTED' THEN p_actor ELSE submitted_by END,
               submitted_date= CASE WHEN p_status='SUBMITTED' THEN SYSTIMESTAMP ELSE submitted_date END
         WHERE charter_id = p_entity_id;
      WHEN 'BUSINESS_CASE' THEN
        UPDATE pmis_business_cases
           SET status = p_status, is_locked = p_lock,
               approved_by   = CASE WHEN p_status='APPROVED' THEN p_actor ELSE approved_by END,
               approved_date = CASE WHEN p_status='APPROVED' THEN SYSTIMESTAMP ELSE approved_date END,
               reject_reason = CASE WHEN p_status='REJECTED' THEN p_reason ELSE reject_reason END
         WHERE business_case_id = p_entity_id;
      WHEN 'PMP' THEN
        UPDATE pmis_pmp
           SET status = p_status, is_locked = p_lock,
               approved_by   = CASE WHEN p_status='APPROVED' THEN p_actor ELSE approved_by END,
               approved_date = CASE WHEN p_status='APPROVED' THEN SYSTIMESTAMP ELSE approved_date END,
               reject_reason = CASE WHEN p_status='REJECTED' THEN p_reason ELSE reject_reason END
         WHERE pmp_id = p_entity_id;
      WHEN 'QPLAN' THEN
        UPDATE pmis_quality_plans
           SET status = p_status, is_locked = p_lock,
               qhead_approved_by   = CASE WHEN p_status='APPROVED' THEN p_actor ELSE qhead_approved_by END,
               qhead_approved_date = CASE WHEN p_status='APPROVED' THEN SYSTIMESTAMP ELSE qhead_approved_date END,
               reject_reason = CASE WHEN p_status='REJECTED' THEN p_reason ELSE reject_reason END
         WHERE quality_plan_id = p_entity_id;
      WHEN 'CR' THEN
        UPDATE pmis_change_requests
           SET status = p_status,
               decided_by   = CASE WHEN p_status IN ('APPROVED','REJECTED') THEN p_actor ELSE decided_by END,
               decided_date = CASE WHEN p_status IN ('APPROVED','REJECTED') THEN SYSTIMESTAMP ELSE decided_date END,
               decision_comments = NVL(p_reason, decision_comments)
         WHERE cr_id = p_entity_id;
      WHEN 'CLOSURE' THEN
        UPDATE pmis_closure_reports
           SET status = p_status,
               approved_by   = CASE WHEN p_status='APPROVED' THEN p_actor ELSE approved_by END,
               approved_date = CASE WHEN p_status='APPROVED' THEN SYSTIMESTAMP ELSE approved_date END,
               reject_reason = CASE WHEN p_status='REJECTED' THEN p_reason ELSE reject_reason END
         WHERE closure_id = p_entity_id;
      WHEN 'DELIVERABLE' THEN
        UPDATE pmis_deliverables
           SET status = CASE WHEN p_status='APPROVED' THEN 'ACCEPTED'
                             WHEN p_status='REJECTED' THEN 'REJECTED'
                             ELSE status END,
               acceptance_date = CASE WHEN p_status='APPROVED' THEN SYSDATE ELSE acceptance_date END,
               accepted_by_id  = CASE WHEN p_status='APPROVED' THEN p_actor ELSE accepted_by_id END
         WHERE deliverable_id = p_entity_id;
      ELSE
        RAISE_APPLICATION_ERROR(-20410, 'Unknown workflow entity type: ' || p_entity_type);
    END CASE;
  END set_artifact_state;

  --------------------------------------------------------------------------
  FUNCTION tat_days (p_entity_type IN VARCHAR2) RETURN NUMBER IS
    v_days NUMBER;
  BEGIN
    SELECT tat_days INTO v_days
      FROM pmis_escalation_matrix
     WHERE entity_type = p_entity_type AND priority IS NULL AND is_active = 'Y'
     FETCH FIRST 1 ROWS ONLY;
    RETURN NVL(v_days, 5);
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 5;
  END tat_days;

  --------------------------------------------------------------------------
  PROCEDURE submit (p_entity_type IN VARCHAR2,
                    p_entity_id   IN NUMBER,
                    p_project_id  IN NUMBER,
                    p_approver_id IN NUMBER,
                    p_approver_role IN VARCHAR2 DEFAULT 'APPROVER',
                    p_step_no     IN NUMBER DEFAULT 1) IS
    v_actor NUMBER := pmis_util.current_user_id;
    v_due   DATE   := TRUNC(SYSDATE) + tat_days(p_entity_type);
  BEGIN
    IF p_approver_id IS NULL THEN
      RAISE_APPLICATION_ERROR(-20411, 'No approver assigned. Set the approving authority first.');
    END IF;

    -- Lock artifact + set SUBMITTED (CR uses SUBMITTED, deliverable uses DELIVERED).
    set_artifact_state(p_entity_type, p_entity_id, 'SUBMITTED', 'Y', v_actor);

    INSERT INTO pmis_approvals
      (project_id, entity_type, entity_id, step_no, approver_id, approver_role,
       action, due_date)
    VALUES
      (p_project_id, p_entity_type, p_entity_id, p_step_no, p_approver_id,
       p_approver_role, 'PENDING', v_due);

    pmis_notify.enqueue(
      p_recipient_id => p_approver_id,
      p_notif_type   => 'APPROVAL_REQ',
      p_subject      => 'Approval required: ' || p_entity_type,
      p_body         => 'A ' || p_entity_type || ' has been submitted for your approval. '
                        || 'Please review and Approve / Reject / Request Changes in PMIS. '
                        || 'Due by ' || TO_CHAR(v_due,'DD-Mon-YYYY') || '.',
      p_project_id   => p_project_id,
      p_entity_type  => p_entity_type,
      p_entity_id    => p_entity_id,
      p_priority     => 'HIGH');

    pmis_util.log_audit(p_project_id, p_entity_type, p_entity_id, 'SUBMIT');
    pmis_util.log_activity(p_project_id, 'SUBMIT',
       p_entity_type || ' submitted for approval', p_entity_type, p_entity_id);
  END submit;

  --------------------------------------------------------------------------
  PROCEDURE approve (p_approval_id IN NUMBER,
                     p_comments    IN VARCHAR2 DEFAULT NULL) IS
    v_appr  pmis_approvals%ROWTYPE;
    v_actor NUMBER := pmis_util.current_user_id;
    v_next  NUMBER;
  BEGIN
    SELECT * INTO v_appr FROM pmis_approvals WHERE approval_id = p_approval_id FOR UPDATE;

    IF v_appr.action <> 'PENDING' THEN
      RAISE_APPLICATION_ERROR(-20412, 'This approval has already been actioned.');
    END IF;
    IF v_appr.approver_id <> v_actor AND pmis_sec.is_admin = FALSE THEN
      RAISE_APPLICATION_ERROR(-20413, 'You are not the designated approver for this item.');
    END IF;

    UPDATE pmis_approvals
       SET action = 'APPROVED', comments = p_comments, acted_date = SYSTIMESTAMP
     WHERE approval_id = p_approval_id;

    -- Is there a further pending step for the same entity?
    SELECT MIN(step_no) INTO v_next
      FROM pmis_approvals
     WHERE entity_type = v_appr.entity_type
       AND entity_id   = v_appr.entity_id
       AND action = 'PENDING';

    IF v_next IS NULL THEN
      -- Final approval reached.
      set_artifact_state(v_appr.entity_type, v_appr.entity_id, 'APPROVED', 'Y', v_actor);

      -- Charter approval activates the project workspace.
      IF v_appr.entity_type = 'CHARTER' THEN
        UPDATE pmis_projects
           SET status = 'ACTIVE', lifecycle_status = 'PLANNING'
         WHERE project_id = v_appr.project_id
           AND status <> 'CLOSED';
      ELSIF v_appr.entity_type = 'CLOSURE' THEN
        -- Closure approval archives the project (read-only).
        UPDATE pmis_projects
           SET status = 'CLOSED', lifecycle_status = 'CLOSED',
               is_locked = 'Y', actual_finish = NVL(actual_finish, SYSDATE)
         WHERE project_id = v_appr.project_id;
      END IF;

      pmis_notify.enqueue_project(
        p_project_id => v_appr.project_id,
        p_notif_type => 'INFO',
        p_subject    => v_appr.entity_type || ' approved',
        p_body       => 'The ' || v_appr.entity_type || ' has been approved.'
                        || CASE WHEN p_comments IS NOT NULL
                                THEN ' Approver note: ' || p_comments ELSE '' END,
        p_entity_type => v_appr.entity_type,
        p_entity_id   => v_appr.entity_id);
    END IF;

    pmis_util.log_audit(v_appr.project_id, v_appr.entity_type, v_appr.entity_id,
                        'APPROVE', 'action', 'PENDING', 'APPROVED');
    pmis_util.log_activity(v_appr.project_id, 'APPROVE',
        v_appr.entity_type || ' approved', v_appr.entity_type, v_appr.entity_id);
  END approve;

  --------------------------------------------------------------------------
  PROCEDURE reject (p_approval_id IN NUMBER,
                    p_reason      IN VARCHAR2) IS
    v_appr  pmis_approvals%ROWTYPE;
    v_actor NUMBER := pmis_util.current_user_id;
    v_pm    NUMBER;
  BEGIN
    IF p_reason IS NULL THEN
      RAISE_APPLICATION_ERROR(-20414, 'A reason is mandatory when rejecting.');
    END IF;
    SELECT * INTO v_appr FROM pmis_approvals WHERE approval_id = p_approval_id FOR UPDATE;

    UPDATE pmis_approvals
       SET action = 'REJECTED', comments = p_reason, acted_date = SYSTIMESTAMP
     WHERE approval_id = p_approval_id;

    -- Unlock the artifact so the PM can edit & resubmit.
    set_artifact_state(v_appr.entity_type, v_appr.entity_id, 'REJECTED', 'N', v_actor, p_reason);

    SELECT pm_user_id INTO v_pm FROM pmis_projects WHERE project_id = v_appr.project_id;
    pmis_notify.enqueue(v_pm, 'INFO',
      v_appr.entity_type || ' rejected',
      'The ' || v_appr.entity_type || ' was rejected. Reason: ' || p_reason
      || '. It has been unlocked for editing and resubmission.',
      v_appr.project_id, v_appr.entity_type, v_appr.entity_id, NULL, 'BOTH', 'HIGH');

    pmis_util.log_audit(v_appr.project_id, v_appr.entity_type, v_appr.entity_id,
                        'REJECT', 'reason', NULL, p_reason);
    pmis_util.log_activity(v_appr.project_id, 'REJECT',
        v_appr.entity_type || ' rejected: ' || p_reason, v_appr.entity_type, v_appr.entity_id);
  END reject;

  --------------------------------------------------------------------------
  PROCEDURE request_changes (p_approval_id IN NUMBER,
                             p_comments    IN VARCHAR2) IS
    v_appr  pmis_approvals%ROWTYPE;
    v_actor NUMBER := pmis_util.current_user_id;
    v_pm    NUMBER;
  BEGIN
    IF p_comments IS NULL THEN
      RAISE_APPLICATION_ERROR(-20415, 'Please provide the requested changes.');
    END IF;
    SELECT * INTO v_appr FROM pmis_approvals WHERE approval_id = p_approval_id FOR UPDATE;

    UPDATE pmis_approvals
       SET action = 'CHANGES_REQUESTED', comments = p_comments, acted_date = SYSTIMESTAMP
     WHERE approval_id = p_approval_id;

    -- Return artifact to DRAFT and unlock.
    set_artifact_state(v_appr.entity_type, v_appr.entity_id, 'DRAFT', 'N', v_actor, p_comments);

    SELECT pm_user_id INTO v_pm FROM pmis_projects WHERE project_id = v_appr.project_id;
    pmis_notify.enqueue(v_pm, 'INFO',
      'Changes requested: ' || v_appr.entity_type,
      'The approver requested changes to the ' || v_appr.entity_type
      || '. Comments: ' || p_comments,
      v_appr.project_id, v_appr.entity_type, v_appr.entity_id, NULL, 'BOTH', 'HIGH');

    pmis_util.log_activity(v_appr.project_id, 'CHANGES_REQUESTED',
        v_appr.entity_type || ' changes requested', v_appr.entity_type, v_appr.entity_id);
  END request_changes;

END pmis_wf;
/
