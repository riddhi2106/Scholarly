-- Scholarly - Reviewer onboarding and manuscript assets
-- Run after db/schema/01_core_tables.sql and db/schema/08_review_tables.sql.

-- Additive migration for databases created before the chair role existed.
ALTER TABLE USER_ACCOUNTS DROP CONSTRAINT IF EXISTS user_accounts_system_role_check;
ALTER TABLE USER_ACCOUNTS ADD CONSTRAINT user_accounts_system_role_check
    CHECK (system_role IN ('admin', 'chair', 'user'));

CREATE TABLE IF NOT EXISTS REVIEWER_APPLICATIONS (
    application_id BIGSERIAL PRIMARY KEY,
    person_id BIGINT NOT NULL REFERENCES PEOPLE(person_id) ON DELETE CASCADE,
    bio TEXT NOT NULL,
    research_keywords TEXT NOT NULL,
    orcid VARCHAR(40),
    credential_summary TEXT NOT NULL,
    years_experience SMALLINT CHECK (years_experience IS NULL OR years_experience BETWEEN 0 AND 80),
    application_status VARCHAR(20) NOT NULL DEFAULT 'pending'
        CHECK (application_status IN ('pending', 'approved', 'rejected', 'withdrawn')),
    reviewed_by_person_id BIGINT REFERENCES PEOPLE(person_id) ON DELETE SET NULL,
    reviewed_at TIMESTAMPTZ,
    submitted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_reviewer_application_open
    ON REVIEWER_APPLICATIONS(person_id)
    WHERE application_status IN ('pending', 'approved');

CREATE INDEX IF NOT EXISTS idx_reviewer_applications_status
    ON REVIEWER_APPLICATIONS(application_status, submitted_at DESC);

CREATE TABLE IF NOT EXISTS PAPER_FILES (
    file_id BIGSERIAL PRIMARY KEY,
    paper_id BIGINT NOT NULL REFERENCES PAPERS(paper_id) ON DELETE CASCADE,
    uploaded_by_person_id BIGINT NOT NULL REFERENCES PEOPLE(person_id) ON DELETE RESTRICT,
    storage_key TEXT NOT NULL UNIQUE,
    original_file_name VARCHAR(255) NOT NULL,
    mime_type VARCHAR(120) NOT NULL,
    file_size_bytes INTEGER NOT NULL CHECK (file_size_bytes > 0 AND file_size_bytes <= 15728640),
    content_hash CHAR(64) NOT NULL,
    uploaded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_one_manuscript_per_paper
    ON PAPER_FILES(paper_id);

CREATE INDEX IF NOT EXISTS idx_paper_files_uploader
    ON PAPER_FILES(uploaded_by_person_id);

COMMENT ON TABLE REVIEWER_APPLICATIONS IS
    'Credentialed reviewer applications. Approval is separate from conference membership.';
COMMENT ON TABLE PAPER_FILES IS
    'Metadata for manuscript files stored by the application in protected storage.';
