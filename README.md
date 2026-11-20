# Scholarly — A Conflict-Aware Peer Review Management System

DBMS Experiential Learning, Level 3 Project — PES University

Conferences receive hundreds of papers that must be matched to qualified, unbiased
reviewers. Done by hand, conflicts of interest get missed and reviewer workloads end
up uneven.

Scholarly is a PostgreSQL database that manages the whole review cycle: submission,
conflict detection, reviewer assignment, review collection and final decision. The
schema is normalised to BCNF and models the many-to-many links between authors and
papers, reviewers and topics, and reviewers and assignments. A Next.js application
sits on top of it.

**The database does the enforcement, not the application.**

- Triggers flag conflicts of interest from co-authorship and shared affiliation, and
  block any assignment that violates one.
- A stored procedure assigns *k* reviewers per paper, avoiding conflicts, matching
  expertise and balancing load.
- Views enforce double-blind rules so each role sees only what it should.
- A row lock inside the workload trigger keeps reviewer limits intact under
  concurrent assignment.
- Analytical queries surface reviewer disagreement, scoring bias and papers with no
  eligible expert.

Tested on a synthetic set of 200 papers and 50 reviewers.

---

## Repository Layout

```
db/
  schema/
    01_core_tables.sql          12 core tables: identity, conferences, papers, topics
    06_vector_embeddings.sql    pgvector embedding tables + HNSW indexes
    08_review_tables.sql        6 review tables: expertise, COI, assignments,
                                reviews, decisions, audit
    09_application_extensions.sql reviewer applications and protected manuscript metadata
  procedures/
    02_advanced_features.sql    submission triggers, sp_submit_paper, author view
    09_review_features.sql      COI detection, assignment procedure, workload
                                enforcement, double-blind views, audit triggers
  seeds/
    03_seed_data.sql            small hand-written demonstration dataset
    11_app_demo_data.sql        extended web-app fixture: 60 papers and timeline states
    07_vector_seed_and_test.sql embedding seed and similarity test
    10_review_seed_data.sql     200 papers / 50 reviewers synthetic dataset
    15_riddhi_reviewer_assignments.sql  Riddhi reviewer dashboard fixture
    16_assign_paper1_to_sanjay.sql      Assign paper 1 to Sanjay
    17_chair_reviewer_matching_fixture.sql chair account, onboarding fixture, and 120 extra matched papers
  queries/
    05_demonstration_queries.sql  core platform queries
    11_review_analytics.sql       disagreement, bias, coverage, audit analytics
  tests/
    04_constraint_tests.sql       core platform negative tests
    12_review_constraint_tests.sql review pipeline negative tests (15)
    13_concurrency_test.sh        two-session reviewer quota race test
  tools/
    generate_er_diagram.py      emits the conceptual ER diagram (Chen notation)
    generate_schema_docs.py     introspects a live database to emit the
                                relational schema diagram and data dictionary
    capture_execution_logs.sh   rebuilds the database and saves all CLI output
    capture_screenshots.js      drives the running app to capture the walkthrough
docs/
  TECHNICAL_DOCUMENTATION.md       Core Platform module
  REVIEW_PIPELINE_DOCUMENTATION.md Review & Evaluation module
  RELATIONAL_SCHEMA.md             relational schema + full data dictionary
  er_diagram.{png,svg,dot}         conceptual ER diagram, Chen notation
  relational_schema.{png,svg,dot}  logical relational schema, Elmasri notation
  logs/                            captured execution output of every script
  screenshots/                     application walkthrough
src/                               Next.js application (App Router, TypeScript)
```

The numeric prefixes are the execution order.

---

## Design

The design is recorded as two separate artifacts, because a conceptual model and
a logical schema are not the same thing.

### Entity Relationship Diagram — conceptual, Chen notation

![Scholarly ER diagram](docs/er_diagram.png)

Fourteen entity types and eighteen relationship types. Rectangles are entities,
double rectangles weak entities, diamonds relationships, double diamonds
identifying relationships, ellipses attributes with key attributes underlined.
Cardinality ratios are marked `1`, `M`, `N`, and a double line means total
participation. The triangle is the `PERSON` specialization into `AUTHOR` and
`REVIEWER`. Link tables do not appear here; they are M:N relationships.

### Relational Schema Diagram — logical, Elmasri notation

![Scholarly relational schema](docs/relational_schema.png)

The twenty relations the conceptual model maps onto, every attribute, primary
keys underlined, and an arrow from each of the twenty-six foreign keys to the
primary key attribute it references.

`docs/RELATIONAL_SCHEMA.md` holds the same schema in text, the full data
dictionary, and the ER-to-relational mapping rules that take you from the first
diagram to the second.

The relational schema diagram and the data dictionary are **generated by
introspecting a live database**, not drawn by hand, so they cannot drift from
the schema:

```bash
python3 db/tools/generate_schema_docs.py scholarly
dot -Tpng -Gdpi=120 docs/relational_schema.dot -o docs/relational_schema.png
```

The ER diagram is hand-derived, because which tables are entities and which are
relationships is a design decision and cannot be read out of a catalog:

```bash
python3 db/tools/generate_er_diagram.py
dot -Tpng -Gdpi=130 docs/er_diagram.dot -o docs/er_diagram.png
```

## Demonstration Artifacts

| Artifact | Location |
| :--- | :--- |
| Conceptual ER diagram | `docs/er_diagram.*` |
| Relational schema diagram | `docs/relational_schema.*` |
| Relational schema and data dictionary | `docs/RELATIONAL_SCHEMA.md` |
| Execution logs for every script | `docs/logs/` |
| Application screenshots | `docs/screenshots/` |

Regenerate the logs at any time with `./db/tools/capture_execution_logs.sh`,
which rebuilds the database from scratch and captures the real CLI output.

---

## Module Split

| Module | Owner | Tables |
| :--- | :--- | :--- |
| Core Platform — identity, affiliations, conferences, papers, topics | Riddhi Mundada | 12 |
| Review & Evaluation — expertise, conflicts, assignments, reviews, decisions, audit | Sanchita Sunil | 6 |
| Vector embeddings | Core Platform | 2 |

20 tables in total.

---

## Prerequisites

- PostgreSQL 14 or later (developed and verified on 16.15)
- Node.js 18 or later
- The `citext` extension (ships with PostgreSQL)
- The `vector` extension (pgvector), **optional** — only needed for
  `06_vector_embeddings.sql` and `07_vector_seed_and_test.sql`. Everything else runs
  without it.

---

## Database Setup

```bash
# 1. Create the database
createdb scholarly

# 2. Core platform: schema, triggers and procedures, demonstration data
psql -d scholarly -f db/schema/01_core_tables.sql
psql -d scholarly -f db/procedures/02_advanced_features.sql
psql -d scholarly -f db/seeds/03_seed_data.sql
psql -d scholarly -f db/seeds/11_app_demo_data.sql
psql -d scholarly -f db/tests/14_submission_deadline_test.sql

# 3. Core platform queries and constraint tests
psql -d scholarly -f db/queries/05_demonstration_queries.sql
psql -d scholarly -f db/tests/04_constraint_tests.sql

# 4. Vector embeddings (skip if pgvector is not installed)
psql -d scholarly -f db/schema/06_vector_embeddings.sql
psql -d scholarly -f db/seeds/07_vector_seed_and_test.sql

# 5. Review pipeline: schema, logic, synthetic dataset
psql -d scholarly -f db/schema/08_review_tables.sql
psql -d scholarly -f db/schema/09_application_extensions.sql
psql -d scholarly -f db/procedures/09_review_features.sql
psql -d scholarly -f db/seeds/10_review_seed_data.sql
psql -d scholarly -f db/seeds/15_riddhi_reviewer_assignments.sql
psql -d scholarly -f db/seeds/16_assign_paper1_to_sanjay.sql
psql -d scholarly -f db/seeds/17_chair_reviewer_matching_fixture.sql

# 6. Review pipeline analytics and tests
psql -d scholarly -f db/queries/11_review_analytics.sql
psql -d scholarly -f db/tests/12_review_constraint_tests.sql
./db/tests/13_concurrency_test.sh scholarly
```

Steps 3, 6 and the constraint tests print `PASSED` / `FAILED` notices. All tests are
expected to pass.

`10_review_seed_data.sql` is idempotent and can be re-run; it clears its own
conference before reloading.

---

## Application Setup

Create `.env.local` in the repository root:

```bash
PGHOST=localhost
PGPORT=5432
PGUSER=your_postgres_user
PGPASSWORD=your_postgres_password
PGDATABASE=scholarly
JWT_SECRET=replace_with_a_long_random_string
```

Then:

```bash
npm install
npm run dev
```

The app runs at http://localhost:3000.

Seeded accounts all use the password `Password123!`. For example
`alice@mit.edu` (admin), `chair@scholarly.org` (chair), or
`bob@stanford.edu` (user). Reviewer applicants are not eligible for automatic
assignment until a chair approves their application and enrolls them in a
conference.

---

## What to Look At

If you are marking this or reviewing it, the parts worth reading are:

1. **`db/procedures/09_review_features.sql`** — the conflict detection rules, the
   assignment procedure, and the `SELECT ... FOR UPDATE` that makes the reviewer
   quota concurrency-safe.
2. **`db/queries/11_review_analytics.sql` Q2** — reviewer scoring bias, computed by
   comparing each review to the mean of the other reviewers on the same paper, which
   controls for paper quality.
3. **`db/tests/13_concurrency_test.sh`** — two real sessions racing for the last slot
   in a reviewer's quota; exactly one wins.
4. **`docs/REVIEW_PIPELINE_DOCUMENTATION.md` section 11** — the known limitations,
   written honestly rather than omitted.
