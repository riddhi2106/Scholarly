import { NextResponse } from 'next/server';
import { getClient, query } from '@/lib/db';
import { getSession } from '@/lib/auth';

export const dynamic = 'force-dynamic';

async function requireChair() {
  const session = await getSession();
  if (!session) return { error: NextResponse.json({ error: 'Unauthorized' }, { status: 401 }) };
  if (session.role !== 'chair' && session.role !== 'admin') {
    return { error: NextResponse.json({ error: 'Chair or admin access required.' }, { status: 403 }) };
  }
  return { session };
}

export async function GET() {
  const auth = await requireChair();
  if (auth.error) return auth.error;
  const session = auth.session!;

  const conferenceFilter = session.role === 'admin' ? '' : `WHERE EXISTS (
    SELECT 1 FROM CONFERENCE_MEMBERSHIPS cm
    WHERE cm.conference_id = c.conference_id AND cm.person_id = $1 AND cm.role = 'chair' AND cm.membership_status = 'active'
  )`;
  const params = session.role === 'admin' ? [] : [session.personId];
  const conferences = await query(
    `SELECT c.conference_id, c.name, c.acronym, c.year, c.status,
            COUNT(DISTINCT p.paper_id)::int AS paper_count,
            COUNT(DISTINCT CASE WHEN p.submission_status = 'under_review' THEN p.paper_id END)::int AS under_review_count,
            COUNT(DISTINCT CASE WHEN p.submission_status IN ('accepted', 'rejected') THEN p.paper_id END)::int AS decided_count
       FROM CONFERENCES c
       LEFT JOIN PAPERS p ON p.conference_id = c.conference_id
       ${conferenceFilter}
      GROUP BY c.conference_id ORDER BY c.year DESC, c.acronym`, params);

  const conferenceIds = conferences.rows.map((row: any) => Number(row.conference_id));
  const paperRows = conferenceIds.length
    ? await query(`SELECT * FROM v_chair_paper_overview WHERE conference_id = ANY($1::bigint[]) ORDER BY conference_id, paper_id`, [conferenceIds])
    : { rows: [] } as any;

  const applications = await query(
    `SELECT ra.application_id, ra.person_id, ra.bio, ra.research_keywords, ra.orcid,
            ra.credential_summary, ra.years_experience, ra.application_status, ra.submitted_at,
            p.full_name, p.email,
            COALESCE(json_agg(DISTINCT jsonb_build_object('topic_id', t.topic_id, 'topic_name', t.topic_name, 'expertise_level', rt.expertise_level))
              FILTER (WHERE t.topic_id IS NOT NULL), '[]'::json) AS expertise
       FROM REVIEWER_APPLICATIONS ra
       JOIN PEOPLE p ON p.person_id = ra.person_id
       LEFT JOIN REVIEWER_TOPICS rt ON rt.reviewer_person_id = ra.person_id
       LEFT JOIN TOPICS t ON t.topic_id = rt.topic_id
      GROUP BY ra.application_id, p.person_id ORDER BY ra.application_status, ra.submitted_at DESC`);

  const reviewers = conferenceIds.length
    ? await query(
        `SELECT cm.conference_id, p.person_id, p.full_name, p.email, rp.reviewer_status, cm.max_active_assignments,
                COUNT(ra.assignment_id) FILTER (WHERE ra.assignment_status IN ('pending', 'accepted'))::int AS current_load,
                COALESCE(json_agg(DISTINCT jsonb_build_object('topic_name', t.topic_name, 'expertise_level', rt.expertise_level))
                  FILTER (WHERE t.topic_id IS NOT NULL), '[]'::json) AS expertise
           FROM CONFERENCE_MEMBERSHIPS cm
           JOIN PEOPLE p ON p.person_id = cm.person_id
           JOIN REVIEWER_PROFILES rp ON rp.person_id = p.person_id
           LEFT JOIN REVIEWER_TOPICS rt ON rt.reviewer_person_id = p.person_id
           LEFT JOIN TOPICS t ON t.topic_id = rt.topic_id
           LEFT JOIN REVIEW_ASSIGNMENTS ra ON ra.reviewer_person_id = p.person_id
             AND ra.paper_id IN (SELECT paper_id FROM PAPERS WHERE conference_id = cm.conference_id)
          WHERE cm.role = 'reviewer' AND cm.conference_id = ANY($1::bigint[])
          GROUP BY cm.conference_id, p.person_id, rp.reviewer_status, cm.max_active_assignments
          ORDER BY cm.conference_id, p.full_name`, [conferenceIds])
    : { rows: [] } as any;

  return NextResponse.json({ conferences: conferences.rows, papers: paperRows.rows, applications: applications.rows, reviewers: reviewers.rows });
}

async function canManageConference(session: any, conferenceId: number) {
  if (session.role === 'admin') return true;
  const result = await query(
    `SELECT EXISTS (SELECT 1 FROM CONFERENCE_MEMBERSHIPS WHERE conference_id = $1 AND person_id = $2 AND role = 'chair' AND membership_status = 'active') AS allowed`,
    [conferenceId, session.personId]
  );
  return result.rows[0]?.allowed === true;
}

export async function POST(request: Request) {
  const auth = await requireChair();
  if (auth.error) return auth.error;
  const session = auth.session!;
  const body = await request.json();
  const action = String(body.action || '');

  if (action === 'assign') {
    const paperId = Number(body.paperId);
    const paper = await query('SELECT conference_id FROM PAPERS WHERE paper_id = $1', [paperId]);
    if (!paper.rowCount || !(await canManageConference(session, Number(paper.rows[0].conference_id)))) return NextResponse.json({ error: 'You do not manage this conference.' }, { status: 403 });
    const requested = Math.min(5, Math.max(1, Number(body.reviewerCount || 3)));
    try {
      await query('CALL sp_assign_reviewers($1, $2, $3, $4, NULL)', [paperId, requested, session.personId, Number(body.dueInDays || 30)]);
      const count = await query(`SELECT COUNT(*)::int AS assigned FROM REVIEW_ASSIGNMENTS WHERE paper_id = $1 AND assignment_status IN ('pending', 'accepted')`, [paperId]);
      return NextResponse.json({ success: true, assigned: count.rows[0].assigned });
    } catch (error: any) {
      return NextResponse.json({ error: error.message || 'Automatic assignment failed.' }, { status: 400 });
    }
  }

  if (action === 'decision') {
    const paperId = Number(body.paperId);
    const paper = await query('SELECT conference_id FROM PAPERS WHERE paper_id = $1', [paperId]);
    if (!paper.rowCount || !(await canManageConference(session, Number(paper.rows[0].conference_id)))) return NextResponse.json({ error: 'You do not manage this conference.' }, { status: 403 });
    if (!['accept', 'reject', 'major_revision', 'minor_revision'].includes(body.outcome)) return NextResponse.json({ error: 'Invalid decision.' }, { status: 400 });
    await query(
      `INSERT INTO DECISIONS (paper_id, decided_by_person_id, outcome, rationale)
       VALUES ($1, $2, $3, $4)
       ON CONFLICT (paper_id) DO UPDATE SET decided_by_person_id = EXCLUDED.decided_by_person_id, outcome = EXCLUDED.outcome, rationale = EXCLUDED.rationale, decided_at = NOW()`,
      [paperId, session.personId, body.outcome, body.rationale || null]
    );
    return NextResponse.json({ success: true });
  }

  if (action === 'membership') {
    const conferenceId = Number(body.conferenceId);
    if (!(await canManageConference(session, conferenceId))) return NextResponse.json({ error: 'You do not manage this conference.' }, { status: 403 });
    await query(
      `INSERT INTO CONFERENCE_MEMBERSHIPS (conference_id, person_id, role, membership_status, max_active_assignments)
       VALUES ($1, $2, 'reviewer', 'active', $3)
       ON CONFLICT (conference_id, person_id, role) DO UPDATE SET membership_status = 'active', max_active_assignments = EXCLUDED.max_active_assignments`,
      [conferenceId, Number(body.personId), Number(body.maxActiveAssignments || 6)]
    );
    return NextResponse.json({ success: true });
  }

  if (action === 'application') {
    const applicationId = Number(body.applicationId);
    const approved = body.status === 'approved';
    const application = await query('SELECT person_id FROM REVIEWER_APPLICATIONS WHERE application_id = $1', [applicationId]);
    if (!application.rowCount) return NextResponse.json({ error: 'Reviewer application not found.' }, { status: 404 });
    const conferenceId = Number(body.conferenceId || 0);
    if (approved && conferenceId && !(await canManageConference(session, conferenceId))) return NextResponse.json({ error: 'You do not manage this conference.' }, { status: 403 });
    const client = await getClient();
    try {
      await client.query('BEGIN');
      await client.query(`UPDATE REVIEWER_APPLICATIONS SET application_status = $2, reviewed_by_person_id = $3, reviewed_at = NOW(), updated_at = NOW() WHERE application_id = $1`, [applicationId, approved ? 'approved' : 'rejected', session.personId]);
      await client.query(`UPDATE REVIEWER_PROFILES SET reviewer_status = $2 WHERE person_id = $1`, [Number(application.rows[0].person_id), approved ? 'active' : 'suspended']);
      if (approved && conferenceId) {
        await client.query(`INSERT INTO CONFERENCE_MEMBERSHIPS (conference_id, person_id, role, membership_status, max_active_assignments) VALUES ($1, $2, 'reviewer', 'active', $3) ON CONFLICT (conference_id, person_id, role) DO UPDATE SET membership_status = 'active', max_active_assignments = EXCLUDED.max_active_assignments`, [conferenceId, Number(application.rows[0].person_id), Number(body.maxActiveAssignments || 6)]);
      }
      await client.query('COMMIT');
      return NextResponse.json({ success: true });
    } catch (error: any) {
      await client.query('ROLLBACK');
      return NextResponse.json({ error: error.message || 'Could not update application.' }, { status: 400 });
    } finally {
      client.release();
    }
  }

  return NextResponse.json({ error: 'Unknown chair action.' }, { status: 400 });
}
