-- ============================================================================
-- Scholarly - Assign Paper 1 to Sanjay
--
-- Assigns paper 1 to the newly added Sanjay reviewer. The paper must include
-- Riddhi Sharma as an author, and the normal COI/workload triggers remain in
-- force. If Sanjay has a conflict with the paper, this script stops instead
-- of bypassing the review safeguards.
-- ============================================================================

DO $$
DECLARE
    v_sanjay_id BIGINT;
    v_riddhi_id BIGINT;
    v_conference_id BIGINT;
BEGIN
    SELECT p.person_id
    INTO v_sanjay_id
    FROM PEOPLE p
    WHERE lower(p.full_name) LIKE 'sanjay%'
    ORDER BY p.person_id
    LIMIT 1;

    IF v_sanjay_id IS NULL THEN
        RAISE EXCEPTION 'Could not find a Sanjay reviewer in PEOPLE';
    END IF;

    SELECT p.person_id
    INTO v_riddhi_id
    FROM PEOPLE p
    WHERE lower(p.full_name) LIKE 'riddhi%'
    ORDER BY CASE WHEN lower(p.email::text) = 'riddhi@pes.edu' THEN 0 ELSE 1 END, p.person_id
    LIMIT 1;

    IF v_riddhi_id IS NULL THEN
        RAISE EXCEPTION 'Could not find Riddhi Sharma in PEOPLE';
    END IF;

    SELECT p.conference_id
    INTO v_conference_id
    FROM PAPERS p
    WHERE p.paper_id = 1;

    IF v_conference_id IS NULL THEN
        RAISE EXCEPTION 'Paper 1 does not exist';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM PAPER_AUTHORS pa
        WHERE pa.paper_id = 1
          AND pa.author_person_id = v_riddhi_id
    ) THEN
        RAISE EXCEPTION 'Paper 1 is not authored by the selected Riddhi account';
    END IF;

    IF fn_has_conflict(1, v_sanjay_id) THEN
        RAISE EXCEPTION
            'Sanjay (%) has a conflict of interest with paper 1; assignment was not created',
            v_sanjay_id;
    END IF;

    INSERT INTO REVIEWER_PROFILES (person_id, reviewer_status)
    VALUES (v_sanjay_id, 'active')
    ON CONFLICT (person_id) DO UPDATE SET reviewer_status = 'active';

    INSERT INTO CONFERENCE_MEMBERSHIPS
        (conference_id, person_id, role, membership_status, max_active_assignments)
    VALUES (v_conference_id, v_sanjay_id, 'reviewer', 'active', 6)
    ON CONFLICT (conference_id, person_id, role) DO UPDATE SET
        membership_status = 'active',
        max_active_assignments = EXCLUDED.max_active_assignments;

    INSERT INTO REVIEW_ASSIGNMENTS
        (paper_id, reviewer_person_id, assigned_by_person_id, assignment_status, due_at)
    VALUES (1, v_sanjay_id, NULL, 'pending', NOW() + INTERVAL '21 days')
    ON CONFLICT (paper_id, reviewer_person_id) DO NOTHING;

    UPDATE PAPERS
    SET submission_status = 'under_review'
    WHERE paper_id = 1
      AND submission_status = 'submitted';

    RAISE NOTICE 'Paper 1 assigned to Sanjay (%) for review', v_sanjay_id;
END;
$$;
