-- ============================================================================
-- Scholarly - Extended Application Demo Dataset
--
-- Adds a larger, idempotent dataset for exercising the web application:
--   * 5 conference editions across open, upcoming, in-review and closed states
--   * 40 additional authors, 12 login accounts and 60 papers
--   * 14 additional affiliations/topics and multi-author papers
--   * conference 7 deliberately remains status='open' after its deadline so
--     the timestamp-based submission guard can be tested from the UI/API
--
-- Depends on: db/schema/01_core_tables.sql,
--             db/procedures/02_advanced_features.sql,
--             db/seeds/03_seed_data.sql
-- ============================================================================

-- 1. Additional affiliations
INSERT INTO AFFILIATIONS (affiliation_id, institution_name, institution_domain, country_code) VALUES
(15, 'University of Melbourne', 'unimelb.edu.au', 'AU'),
(16, 'University of Edinburgh', 'ed.ac.uk', 'GB'),
(17, 'University of Amsterdam', 'uva.nl', 'NL'),
(18, 'Seoul National University', 'snu.ac.kr', 'KR'),
(19, 'University of Sao Paulo', 'usp.br', 'BR'),
(20, 'University of Cape Town', 'uct.ac.za', 'ZA'),
(21, 'EPFL', 'epfl.ch', 'CH'),
(22, 'University of Auckland', 'auckland.ac.nz', 'NZ')
ON CONFLICT (affiliation_id) DO NOTHING;

SELECT setval('affiliations_affiliation_id_seq', (SELECT MAX(affiliation_id) FROM AFFILIATIONS));

-- 2. Additional topics
INSERT INTO TOPICS (topic_id, topic_name, description) VALUES
(19, 'Data Observability', 'Monitoring, lineage, drift detection, and operational telemetry for data systems.'),
(20, 'Lakehouse Architecture', 'Table formats, metadata services, and unified analytical storage.'),
(21, 'Federated Databases', 'Cross-organization query processing, governance, and data sovereignty.'),
(22, 'Approximate Query Processing', 'Sampling, sketches, synopsis structures, and fast approximate answers.'),
(23, 'Database Testing', 'Property-based, metamorphic, differential, and fault-injection testing.'),
(24, 'Energy-Efficient Systems', 'Resource-aware execution, carbon accounting, and sustainable storage.'),
(25, 'Data Provenance', 'Lineage graphs, reproducibility, and explanations for derived data.'),
(26, 'Database Administration', 'Operations, migrations, backup, recovery, and workload management.'),
(27, 'Knowledge Graphs', 'Entity linking, graph construction, and reasoning over connected data.'),
(28, 'Multimodal Retrieval', 'Joint search over text, images, audio, and structured metadata.'),
(29, 'Data Governance', 'Policy enforcement, stewardship, access control, and compliance.'),
(30, 'Scientific Data Management', 'Large-scale experimental, simulation, and instrument data pipelines.')
ON CONFLICT (topic_id) DO NOTHING;

SELECT setval('topics_topic_id_seq', (SELECT MAX(topic_id) FROM TOPICS));

-- 3. Additional people and author profiles
INSERT INTO PEOPLE (person_id, full_name, email)
SELECT
    300 + i,
    (ARRAY['Maya','Noah','Aarav','Sana','Leo','Ishita','Mateo','Anika','Jun','Sofia',
           'Ethan','Meera','Owen','Alina','Theo','Nadia','Liam','Tara','Diego','Mina'])
        [1 + ((i - 1) % 20)]
    || ' ' ||
    (ARRAY['Patel','Wilson','Kim','Martin','Singh','Brown','Garcia','Roy','Suzuki','Khan',
           'Taylor','Sharma','Anderson','Costa','Muller','Hassan','Young','Das','Silva','Lee'])
        [1 + (((i * 7) - 1) % 20)]
    || ' (D' || i || ')',
    'demo.author' || i || '@scholarly-test.org'
FROM generate_series(1, 40) AS i
ON CONFLICT (person_id) DO NOTHING;

SELECT setval('people_person_id_seq', (SELECT MAX(person_id) FROM PEOPLE));

INSERT INTO AUTHOR_PROFILES (person_id, profile_status)
SELECT 300 + i, 'active'
FROM generate_series(1, 40) AS i
ON CONFLICT (person_id) DO NOTHING;

-- These accounts all use Password123! and make the fixture easy to explore.
INSERT INTO USER_ACCOUNTS (person_id, password_hash, system_role, account_status)
SELECT
    300 + i,
    '$2b$10$Ml9Y/UqfDW0MHnSjM8YDcueUrcQEvcVesLBN5/J6LV/EznQmby4pa',
    'user',
    'active'
FROM generate_series(1, 12) AS i
ON CONFLICT (person_id) DO NOTHING;

INSERT INTO PERSON_AFFILIATIONS (person_id, affiliation_id, start_date, end_date)
SELECT 300 + i, 15 + ((i - 1) % 8), DATE '2021-01-01' + (i * 11), NULL
FROM generate_series(1, 40) AS i
ON CONFLICT DO NOTHING;

-- 4. Conference editions in different timeline states
INSERT INTO CONFERENCES (
    conference_id, name, acronym, year, description,
    submission_open_at, submission_close_at, review_deadline, status
) VALUES
(
    5, 'International Symposium on Data Platforms', 'ISDP', 2027,
    'A future-facing venue for dependable, scalable, and intelligent data platforms.',
    NOW() + INTERVAL '2 days', NOW() + INTERVAL '45 days', NOW() + INTERVAL '90 days', 'open'
),
(
    6, 'Workshop on Reproducible Data Systems', 'WRDS', 2026,
    'A practical workshop on transparent benchmarks, reproducible pipelines, and open data tooling.',
    NOW() - INTERVAL '20 days', NOW() + INTERVAL '14 days', NOW() + INTERVAL '45 days', 'open'
),
(
    7, 'Applied Data Systems Engineering Forum', 'ADSE', 2026,
    'Historical conference fixture used to test behavior after a submission deadline has elapsed.',
    NOW() - INTERVAL '90 days', NOW() - INTERVAL '3 days', NOW() + INTERVAL '30 days', 'open'
),
(
    8, 'European Conference on Data Infrastructure', 'ECDI', 2025,
    'Conference edition whose submission window is complete and papers are under review.',
    NOW() - INTERVAL '120 days', NOW() - INTERVAL '20 days', NOW() + INTERVAL '20 days', 'in_review'
),
(
    9, 'Foundations of Reliable Querying', 'FRQ', 2025,
    'Archived conference edition for testing historical proceedings and closed workflows.',
    NOW() - INTERVAL '420 days', NOW() - INTERVAL '365 days', NOW() - INTERVAL '300 days', 'closed'
)
ON CONFLICT (conference_id) DO UPDATE SET
    name = EXCLUDED.name,
    acronym = EXCLUDED.acronym,
    year = EXCLUDED.year,
    description = EXCLUDED.description,
    submission_open_at = EXCLUDED.submission_open_at,
    submission_close_at = EXCLUDED.submission_close_at,
    review_deadline = EXCLUDED.review_deadline,
    status = EXCLUDED.status;

SELECT setval('conferences_conference_id_seq', (SELECT MAX(conference_id) FROM CONFERENCES));

-- Chairs for the two application-visible active editions
INSERT INTO CONFERENCE_MEMBERSHIPS (conference_id, person_id, role, membership_status)
VALUES (5, 1, 'chair', 'active'), (6, 1, 'chair', 'active')
ON CONFLICT DO NOTHING;

-- 5. Sixty papers across the two editions accepting submissions
INSERT INTO PAPERS (
    paper_id, conference_id, title, abstract, submission_status, submitted_at, created_by_person_id
)
SELECT
    5000 + i,
    CASE WHEN i % 2 = 0 THEN 5 ELSE 6 END,
    (ARRAY['Auditable','Adaptive','Composable','Efficient','Federated','Resilient',
           'Transparent','Learned','Secure','Sustainable'])[1 + ((i - 1) % 10)]
    || ' ' ||
    (ARRAY['Pipelines','Indexes','Query Plans','Lakehouses','Data Contracts','Workloads',
           'Metadata Services','Graph Stores','Benchmarks','Storage Tiers'])[1 + (((i * 3) - 1) % 10)]
    || ' for Modern Data Platforms',
    'We study a practical architecture for modern data management workloads. The prototype '
    || 'combines reproducible evaluation, workload-aware optimization, and operational safeguards. '
    || 'Experiments across public and synthetic benchmarks report improvements in latency, '
    || 'throughput, and maintainability while preserving correctness under failure.',
    'submitted',
    NOW() - ((i % 12) || ' days')::INTERVAL,
    300 + (1 + ((i - 1) % 40))
FROM generate_series(1, 60) AS i
ON CONFLICT (paper_id) DO NOTHING;

SELECT setval('papers_paper_id_seq', (SELECT MAX(paper_id) FROM PAPERS));

-- Two authors per paper, with deterministic author order
INSERT INTO PAPER_AUTHORS (paper_id, author_person_id, author_order, is_corresponding)
SELECT 5000 + i, 300 + (1 + ((i - 1) % 40)), 1, TRUE
FROM generate_series(1, 60) AS i
ON CONFLICT (paper_id, author_person_id) DO NOTHING;

INSERT INTO PAPER_AUTHORS (paper_id, author_person_id, author_order, is_corresponding)
SELECT 5000 + i, 300 + (1 + (i % 40)), 2, FALSE
FROM generate_series(1, 60) AS i
ON CONFLICT (paper_id, author_person_id) DO NOTHING;

INSERT INTO PAPER_TOPICS (paper_id, topic_id)
SELECT 5000 + i, 19 + ((i - 1) % 12)
FROM generate_series(1, 60) AS i
ON CONFLICT DO NOTHING;

INSERT INTO PAPER_TOPICS (paper_id, topic_id)
SELECT 5000 + i, 19 + ((i + 2) % 12)
FROM generate_series(1, 60) AS i
ON CONFLICT DO NOTHING;

-- Register every demo paper creator as an author in its conference.
INSERT INTO CONFERENCE_MEMBERSHIPS (conference_id, person_id, role, membership_status)
SELECT DISTINCT p.conference_id, p.created_by_person_id, 'author', 'active'
FROM PAPERS p
WHERE p.paper_id BETWEEN 5001 AND 5060
ON CONFLICT DO NOTHING;

-- Helpful smoke-test query when the fixture is loaded.
SELECT
    c.acronym,
    c.status,
    c.submission_close_at,
    (c.status = 'open' AND CURRENT_TIMESTAMP <= c.submission_close_at) AS accepts_submissions,
    COUNT(p.paper_id)::INT AS papers
FROM CONFERENCES c
LEFT JOIN PAPERS p ON p.conference_id = c.conference_id
WHERE c.conference_id BETWEEN 5 AND 9
GROUP BY c.conference_id
ORDER BY c.conference_id;
