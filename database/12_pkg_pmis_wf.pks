--------------------------------------------------------------------------------
-- PMIS_WF : generic workflow / approval engine
-- Drives the Draft -> Submitted -> Approved/Rejected/Changes-Requested lifecycle
-- for every approvable artifact. Keeps the artifact's own status column in sync,
-- records decisions in PMIS_APPROVALS, and fires notifications via PMIS_NOTIFY.
--
-- Supported entity types (p_entity_type):
--   CHARTER, BUSINESS_CASE, PMP, QPLAN, CR, CLOSURE, SIGNOFF, DELIVERABLE
--------------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pmis_wf AS

  -- Submit an artifact for approval: locks the artifact, sets status SUBMITTED,
  -- creates a PENDING approval row for p_approver_id with a TAT-based due date,
  -- and notifies the approver.
  PROCEDURE submit (p_entity_type IN VARCHAR2,
                    p_entity_id   IN NUMBER,
                    p_project_id  IN NUMBER,
                    p_approver_id IN NUMBER,
                    p_approver_role IN VARCHAR2 DEFAULT 'APPROVER',
                    p_step_no     IN NUMBER DEFAULT 1);

  -- Approve the current pending step. If it is the last step, marks the artifact
  -- APPROVED and unlocks/activates downstream state; otherwise advances the step.
  PROCEDURE approve (p_approval_id IN NUMBER,
                     p_comments    IN VARCHAR2 DEFAULT NULL);

  -- Reject: sets artifact status REJECTED, unlocks it for editing, logs reason.
  PROCEDURE reject (p_approval_id IN NUMBER,
                    p_reason      IN VARCHAR2);

  -- Request changes: unlocks artifact for the PM to edit and resubmit.
  PROCEDURE request_changes (p_approval_id IN NUMBER,
                             p_comments    IN VARCHAR2);

  -- Helper used by pages: TAT (in days) for an entity type from the matrix.
  FUNCTION tat_days (p_entity_type IN VARCHAR2) RETURN NUMBER;

END pmis_wf;
/
