-- ============================================================================
-- Scholarly - Riddhi Reviewer Demo Fixture
--
-- Registers the Riddhi account from the base seed as a reviewer on WRDS
-- (conference 6)
-- and gives her six conflict-free papers from the extended application seed.
-- The assignment triggers still enforce COI and workload rules.
--
-- Depends on: db/seeds/11_app_demo_data.sql,
--             db/schema/08_review_tables.sql,
--             db/procedures/09_review_features.sql
-- ============================================================================

-- Riddhi already has a login account from 03_seed_data.sql. Resolve her by
-- email/name so this remains safe if her display name changes.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM PEOPLE
        WHERE lower(email::text) = 'riddhi@pes.edu'
           OR lower(full_name) LIKE 'riddhi%'
    ) THEN
        RAISE EXCEPTION 'Could not find a Riddhi account in PEOPLE';
    END IF;
END;
$$;

INSERT INTO REVIEWER_PROFILES (person_id, bio, research_keywords, reviewer_status)
SELECT
    p.person_id,
    'Database researcher and programme committee reviewer for reproducible data systems.',
    'query processing, reproducibility, data platforms, database testing',
    'active'
FROM PEOPLE p
WHERE lower(p.email::text) = 'riddhi@pes.edu'
   OR lower(p.full_name) LIKE 'riddhi%'
ORDER BY CASE WHEN lower(p.email::text) = 'riddhi@pes.edu' THEN 0 ELSE 1 END, p.person_id
LIMIT 1
ON CONFLICT (person_id) DO UPDATE SET
    bio = EXCLUDED.bio,
    research_keywords = EXCLUDED.research_keywords,
    reviewer_status = 'active';

-- Give Riddhi expertise matching the topics carried by the demo papers.
INSERT INTO REVIEWER_TOPICS (reviewer_person_id, topic_id, expertise_level)
WITH riddhi AS (
    SELECT p.person_id
    FROM PEOPLE p
    WHERE lower(p.email::text) = 'riddhi@pes.edu'
       OR lower(p.full_name) LIKE 'riddhi%'
    ORDER BY CASE WHEN lower(p.email::text) = 'riddhi@pes.edu' THEN 0 ELSE 1 END, p.person_id
    LIMIT 1
), topic_data(topic_id, expertise_level) AS (
    VALUES
    (19::BIGINT, 5), -- Data Observability
    (20::BIGINT, 4), -- Lakehouse Architecture
    (23::BIGINT, 5), -- Database Testing
    (24::BIGINT, 4), -- Energy-Efficient Systems
    (26::BIGINT, 4), -- Database Administration
    (29::BIGINT, 5)  -- Data Governance
)
SELECT riddhi.person_id, topic_data.topic_id, topic_data.expertise_level
FROM riddhi
JOIN topic_data ON EXISTS (
    SELECT 1 FROM TOPICS t WHERE t.topic_id = topic_data.topic_id
)
ON CONFLICT (reviewer_person_id, topic_id) DO UPDATE SET
    expertise_level = EXCLUDED.expertise_level;

INSERT INTO CONFERENCE_MEMBERSHIPS
    (conference_id, person_id, role, membership_status, max_active_assignments)
WITH riddhi AS (
    SELECT p.person_id
    FROM PEOPLE p
    WHERE lower(p.email::text) = 'riddhi@pes.edu'
       OR lower(p.full_name) LIKE 'riddhi%'
    ORDER BY CASE WHEN lower(p.email::text) = 'riddhi@pes.edu' THEN 0 ELSE 1 END, p.person_id
    LIMIT 1
)
SELECT 6, riddhi.person_id, 'reviewer', 'active', 6
FROM riddhi
JOIN CONFERENCES c ON c.conference_id = 6
ON CONFLICT (conference_id, person_id, role) DO UPDATE SET
    membership_status = 'active',
    max_active_assignments = EXCLUDED.max_active_assignments;

-- WRDS papers 5001, 5003, ..., 5011 have demo authors from a separate pool
-- and affiliations 15-22, so they do not conflict with Riddhi's affiliation 4.
INSERT INTO REVIEW_ASSIGNMENTS
    (paper_id, reviewer_person_id, assigned_by_person_id, assignment_status, due_at)
SELECT
    p.paper_id,
    riddhi.person_id,
    1,
    'pending',
    NOW() + INTERVAL '21 days'
FROM PAPERS p
CROSS JOIN LATERAL (
    SELECT person_id
    FROM PEOPLE
    WHERE lower(email::text) = 'riddhi@pes.edu'
       OR lower(full_name) LIKE 'riddhi%'
    ORDER BY CASE WHEN lower(email::text) = 'riddhi@pes.edu' THEN 0 ELSE 1 END, person_id
    LIMIT 1
) AS riddhi
WHERE p.conference_id = 6
  AND p.paper_id IN (5001, 5003, 5005, 5007, 5009, 5011)
ON CONFLICT (paper_id, reviewer_person_id) DO NOTHING;

UPDATE PAPERS
SET submission_status = 'under_review'
WHERE conference_id = 6
  AND paper_id IN (5001, 5003, 5005, 5007, 5009, 5011)
  AND submission_status = 'submitted';

-- Also put one existing VLDB paper in Riddhi's queue. This makes the fixture
-- useful even when only the original 03_seed_data.sql has been loaded.
INSERT INTO REVIEWER_TOPICS (reviewer_person_id, topic_id, expertise_level)
WITH riddhi AS (
    SELECT p.person_id
    FROM PEOPLE p
    WHERE lower(p.email::text) = 'riddhi@pes.edu'
       OR lower(p.full_name) LIKE 'riddhi%'
    ORDER BY CASE WHEN lower(p.email::text) = 'riddhi@pes.edu' THEN 0 ELSE 1 END, p.person_id
    LIMIT 1
)
SELECT riddhi.person_id, t.topic_id, 4
FROM riddhi
JOIN TOPICS t ON t.topic_id BETWEEN 1 AND 6
ON CONFLICT (reviewer_person_id, topic_id) DO UPDATE SET
    expertise_level = EXCLUDED.expertise_level;

WITH riddhi AS (
    SELECT p.person_id
    FROM PEOPLE p
    WHERE lower(p.email::text) = 'riddhi@pes.edu'
       OR lower(p.full_name) LIKE 'riddhi%'
    ORDER BY CASE WHEN lower(p.email::text) = 'riddhi@pes.edu' THEN 0 ELSE 1 END, p.person_id
    LIMIT 1
), target_paper AS (
    SELECT p.paper_id, p.conference_id
    FROM PAPERS p
    CROSS JOIN riddhi
    WHERE p.conference_id = 1
      AND NOT fn_has_conflict(p.paper_id, riddhi.person_id)
    ORDER BY p.paper_id
    LIMIT 1
)
INSERT INTO CONFERENCE_MEMBERSHIPS
    (conference_id, person_id, role, membership_status, max_active_assignments)
SELECT target_paper.conference_id, riddhi.person_id, 'reviewer', 'active', 6
FROM target_paper
CROSS JOIN riddhi
ON CONFLICT (conference_id, person_id, role) DO UPDATE SET
    membership_status = 'active',
    max_active_assignments = EXCLUDED.max_active_assignments;

WITH riddhi AS (
    SELECT p.person_id
    FROM PEOPLE p
    WHERE lower(p.email::text) = 'riddhi@pes.edu'
       OR lower(p.full_name) LIKE 'riddhi%'
    ORDER BY CASE WHEN lower(p.email::text) = 'riddhi@pes.edu' THEN 0 ELSE 1 END, p.person_id
    LIMIT 1
), target_paper AS (
    SELECT p.paper_id
    FROM PAPERS p
    CROSS JOIN riddhi
    WHERE p.conference_id = 1
      AND NOT fn_has_conflict(p.paper_id, riddhi.person_id)
    ORDER BY p.paper_id
    LIMIT 1
)
INSERT INTO REVIEW_ASSIGNMENTS
    (paper_id, reviewer_person_id, assigned_by_person_id, assignment_status, due_at)
SELECT target_paper.paper_id, riddhi.person_id, 1, 'pending', NOW() + INTERVAL '21 days'
FROM target_paper
CROSS JOIN riddhi
ON CONFLICT (paper_id, reviewer_person_id) DO NOTHING;

WITH target_paper AS (
    SELECT p.paper_id
    FROM PAPERS p
    WHERE p.conference_id = 1
      AND EXISTS (
          SELECT 1
          FROM REVIEW_ASSIGNMENTS ra
          JOIN PEOPLE r ON r.person_id = ra.reviewer_person_id
          WHERE ra.paper_id = p.paper_id
            AND (lower(r.email::text) = 'riddhi@pes.edu' OR lower(r.full_name) LIKE 'riddhi%')
      )
    ORDER BY p.paper_id
    LIMIT 1
)
UPDATE PAPERS
SET submission_status = 'under_review'
WHERE paper_id IN (SELECT paper_id FROM target_paper)
  AND submission_status = 'submitted';

SELECT
    p.person_id,
    p.full_name,
    COUNT(ra.assignment_id)::INT AS assigned_papers
FROM PEOPLE p
LEFT JOIN REVIEW_ASSIGNMENTS ra
    ON ra.reviewer_person_id = p.person_id
   AND ra.assignment_status IN ('pending', 'accepted')
LEFT JOIN PAPERS paper ON paper.paper_id = ra.paper_id
WHERE lower(p.email::text) = 'riddhi@pes.edu'
   OR lower(p.full_name) LIKE 'riddhi%'
GROUP BY p.person_id, p.full_name
ORDER BY CASE WHEN lower(p.email::text) = 'riddhi@pes.edu' THEN 0 ELSE 1 END, p.person_id
LIMIT 1;
