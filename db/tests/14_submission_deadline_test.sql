-- ==========================================================================
-- Submission deadline regression test
-- Run after db/seeds/11_app_demo_data.sql.
-- ===========================================================================

DO $$
BEGIN
    BEGIN
        INSERT INTO PAPERS (
            conference_id, title, abstract, submission_status, created_by_person_id
        ) VALUES (
            7,
            'Deadline guard regression paper',
            'This insert must be rejected because conference 7 is past its deadline.',
            'submitted',
            3
        );

        RAISE EXCEPTION 'TEST FAILED: expired conference accepted a paper';
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLERRM NOT LIKE '%submission deadline passed%' THEN
                RAISE;
            END IF;
            RAISE NOTICE 'PASSED: expired conference rejected paper submission';
    END;
END;
$$;
