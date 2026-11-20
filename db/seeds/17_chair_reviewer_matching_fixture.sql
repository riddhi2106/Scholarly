-- Scholarly - Chair RBAC, reviewer applications, and larger matching fixture
-- Depends on schema/09_application_extensions.sql and procedures/09_review_features.sql.

-- 1. A dedicated chair account for the application walkthrough.
INSERT INTO PEOPLE (person_id, full_name, email)
VALUES (9, 'Priya Iyer', 'chair@scholarly.org')
ON CONFLICT (person_id) DO NOTHING;

INSERT INTO USER_ACCOUNTS (account_id, person_id, password_hash, system_role, account_status)
VALUES (7, 9, '$2b$10$Ml9Y/UqfDW0MHnSjM8YDcueUrcQEvcVesLBN5/J6LV/EznQmby4pa', 'chair', 'active')
ON CONFLICT (account_id) DO UPDATE SET system_role = 'chair', account_status = 'active';

INSERT INTO AUTHOR_PROFILES (person_id, profile_status) VALUES (9, 'active') ON CONFLICT DO NOTHING;
INSERT INTO PERSON_AFFILIATIONS (person_id, affiliation_id, start_date)
VALUES (9, 3, DATE '2018-01-01') ON CONFLICT DO NOTHING;
INSERT INTO CONFERENCE_MEMBERSHIPS (conference_id, person_id, role, membership_status)
SELECT conference_id, 9, 'chair', 'active'
FROM CONFERENCES WHERE conference_id IN (4, 5, 6)
ON CONFLICT DO NOTHING;

SELECT setval('people_person_id_seq', (SELECT MAX(person_id) FROM PEOPLE));
SELECT setval('user_accounts_account_id_seq', (SELECT MAX(account_id) FROM USER_ACCOUNTS));

-- 2. A visible pending application for the chair quality-gate screen.
INSERT INTO REVIEWER_PROFILES (person_id, bio, research_keywords, reviewer_status)
VALUES (7, 'Senior database engineer with experience reviewing systems papers.', 'query optimization, transaction processing, benchmarking', 'unavailable')
ON CONFLICT (person_id) DO UPDATE SET bio = EXCLUDED.bio, research_keywords = EXCLUDED.research_keywords;

INSERT INTO REVIEWER_APPLICATIONS (person_id, bio, research_keywords, credential_summary, years_experience, application_status)
VALUES (7, 'Senior database engineer with experience reviewing systems papers.', 'query optimization, transaction processing, benchmarking', 'PhD in Computer Science; 12 systems publications; reviewer for two workshops.', 12, 'pending')
ON CONFLICT DO NOTHING;

INSERT INTO REVIEWER_TOPICS (reviewer_person_id, topic_id, expertise_level)
SELECT 7, topic_id, 4 FROM TOPICS WHERE topic_id IN (1, 2, 7, 12)
ON CONFLICT DO NOTHING;

-- 3. Thirty additional active reviewers with distinct topic portfolios.
INSERT INTO PEOPLE (person_id, full_name, email)
SELECT 400 + i, 'Matching Reviewer ' || LPAD(i::text, 2, '0'), 'matching.reviewer' || i || '@scholarly-test.org'
FROM generate_series(1, 30) AS i
ON CONFLICT (person_id) DO NOTHING;

INSERT INTO USER_ACCOUNTS (person_id, password_hash, system_role, account_status)
SELECT 400 + i, '$2b$10$Ml9Y/UqfDW0MHnSjM8YDcueUrcQEvcVesLBN5/J6LV/EznQmby4pa', 'user', 'active'
FROM generate_series(1, 30) AS i
ON CONFLICT (person_id) DO NOTHING;

INSERT INTO REVIEWER_PROFILES (person_id, bio, research_keywords, reviewer_status)
SELECT 400 + i, 'Reviewer ' || i || ' focuses on data management systems and reproducible evaluation.',
       'databases, ' || (SELECT string_agg(topic_name, ', ' ORDER BY topic_id) FROM TOPICS WHERE topic_id IN (1 + ((i + 0) % 18), 1 + ((i + 5) % 18), 1 + ((i + 10) % 18))), 'active'
FROM generate_series(1, 30) AS i
ON CONFLICT (person_id) DO UPDATE SET reviewer_status = 'active';

INSERT INTO PERSON_AFFILIATIONS (person_id, affiliation_id, start_date)
SELECT 400 + i, 1 + ((i - 1) % 6), DATE '2019-01-01' + i
FROM generate_series(1, 30) AS i ON CONFLICT DO NOTHING;

INSERT INTO REVIEWER_TOPICS (reviewer_person_id, topic_id, expertise_level)
SELECT 400 + i, 1 + ((i + offset_value) % 18), 3 + ((i + offset_value) % 3)
FROM generate_series(1, 30) AS i
CROSS JOIN (VALUES (0), (5), (10), (15)) AS offsets(offset_value)
ON CONFLICT (reviewer_person_id, topic_id) DO UPDATE SET expertise_level = EXCLUDED.expertise_level;

INSERT INTO CONFERENCE_MEMBERSHIPS (conference_id, person_id, role, membership_status, max_active_assignments)
SELECT 4, 400 + i, 'reviewer', 'active', 15 FROM generate_series(1, 30) AS i
ON CONFLICT (conference_id, person_id, role) DO UPDATE SET membership_status = 'active', max_active_assignments = 15;

-- 4. One hundred and twenty additional papers with two-to-three topics each.
-- The core submission trigger permits inserts only while the conference is open.
UPDATE CONFERENCES SET status = 'open' WHERE conference_id = 4;
INSERT INTO PEOPLE (person_id, full_name, email)
SELECT 500 + i, 'Matching Author ' || LPAD(i::text, 3, '0'), 'matching.author' || i || '@scholarly-test.org'
FROM generate_series(1, 60) AS i ON CONFLICT (person_id) DO NOTHING;

INSERT INTO AUTHOR_PROFILES (person_id, profile_status)
SELECT 500 + i, 'active' FROM generate_series(1, 60) AS i ON CONFLICT DO NOTHING;

INSERT INTO PERSON_AFFILIATIONS (person_id, affiliation_id, start_date)
SELECT 500 + i, 7 + ((i - 1) % 8), DATE '2020-01-01' + i
FROM generate_series(1, 60) AS i ON CONFLICT DO NOTHING;

INSERT INTO PAPERS (paper_id, conference_id, title, abstract, submission_status, submitted_at, created_by_person_id)
SELECT 7000 + i, 4,
       (ARRAY['Adaptive','Auditable','Composable','Elastic','Learned','Resilient','Secure','Streaming','Verifiable','Workload-Aware'])[1 + ((i - 1) % 10)]
       || ' ' || (ARRAY['Query Plans','Storage Engines','Data Contracts','Vector Indexes','Transaction Schedules','Lakehouse Tables','Graph Pipelines','Workload Models'])[1 + ((i * 3 - 1) % 8)]
       || ' in Production Data Platforms',
       'We present a reproducible systems study of a modern data management technique. The implementation is evaluated under controlled workload shifts, failures, and skew. Results report throughput, tail latency, correctness, and operational cost across multiple baselines.',
       'submitted', NOW() - ((i % 35) || ' days')::interval, 500 + (1 + ((i - 1) % 60))
FROM generate_series(1, 120) AS i ON CONFLICT (paper_id) DO NOTHING;

SELECT setval('papers_paper_id_seq', (SELECT MAX(paper_id) FROM PAPERS));

ALTER TABLE PAPER_AUTHORS ENABLE TRIGGER trg_paper_authors_refresh_coi;
ALTER TABLE PAPER_AUTHORS DISABLE TRIGGER trg_paper_authors_refresh_coi;
INSERT INTO PAPER_AUTHORS (paper_id, author_person_id, author_order, is_corresponding)
SELECT 7000 + i, 500 + (1 + ((i - 1) % 60)), 1, TRUE FROM generate_series(1, 120) AS i
ON CONFLICT (paper_id, author_person_id) DO NOTHING;
INSERT INTO PAPER_AUTHORS (paper_id, author_person_id, author_order, is_corresponding)
SELECT 7000 + i, 500 + (1 + (i % 60)), 2, FALSE FROM generate_series(1, 120) AS i
ON CONFLICT (paper_id, author_person_id) DO NOTHING;
ALTER TABLE PAPER_AUTHORS ENABLE TRIGGER trg_paper_authors_refresh_coi;

INSERT INTO PAPER_TOPICS (paper_id, topic_id)
SELECT 7000 + i, 1 + ((i - 1) % 18) FROM generate_series(1, 120) AS i ON CONFLICT DO NOTHING;
INSERT INTO PAPER_TOPICS (paper_id, topic_id)
SELECT 7000 + i, 1 + ((i + 6) % 18) FROM generate_series(1, 120) AS i ON CONFLICT DO NOTHING;
INSERT INTO PAPER_TOPICS (paper_id, topic_id)
SELECT 7000 + i, 1 + ((i + 12) % 18) FROM generate_series(1, 120) AS i ON CONFLICT DO NOTHING;

INSERT INTO CONFERENCE_MEMBERSHIPS (conference_id, person_id, role, membership_status)
SELECT 4, 500 + i, 'author', 'active' FROM generate_series(1, 60) AS i ON CONFLICT DO NOTHING;

UPDATE CONFERENCES SET status = 'in_review' WHERE conference_id = 4;

DO $$
DECLARE rec RECORD; assigned INTEGER;
BEGIN
  FOR rec IN SELECT paper_id FROM PAPERS WHERE paper_id BETWEEN 7001 AND 7120 ORDER BY paper_id LOOP
    CALL sp_assign_reviewers(rec.paper_id, 3, 9, 30, assigned);
  END LOOP;
END $$;

SELECT 'scaled_matching_fixture' AS fixture,
       (SELECT COUNT(*) FROM PAPERS WHERE paper_id BETWEEN 7001 AND 7120) AS added_papers,
       COUNT(*) FILTER (WHERE reviewer_person_id BETWEEN 401 AND 430 AND paper_id BETWEEN 7001 AND 7120) AS added_assignments
FROM REVIEW_ASSIGNMENTS;
