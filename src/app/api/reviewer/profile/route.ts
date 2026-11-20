import { NextResponse } from 'next/server';
import { getClient, query } from '@/lib/db';
import { getSession } from '@/lib/auth';

export const dynamic = 'force-dynamic';

export async function GET() {
  const session = await getSession();
  if (!session) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const result = await query(
    `SELECT rp.person_id, rp.bio, rp.research_keywords, rp.reviewer_status,
            ra.application_id, ra.orcid, ra.credential_summary, ra.years_experience, ra.application_status,
            COALESCE(json_agg(jsonb_build_object('topic_id', t.topic_id, 'topic_name', t.topic_name, 'expertise_level', rt.expertise_level))
              FILTER (WHERE t.topic_id IS NOT NULL), '[]'::json) AS expertise
       FROM PEOPLE p
       LEFT JOIN REVIEWER_PROFILES rp ON rp.person_id = p.person_id
       LEFT JOIN REVIEWER_APPLICATIONS ra ON ra.person_id = p.person_id
       LEFT JOIN REVIEWER_TOPICS rt ON rt.reviewer_person_id = p.person_id
       LEFT JOIN TOPICS t ON t.topic_id = rt.topic_id
      WHERE p.person_id = $1
      GROUP BY rp.person_id, rp.bio, rp.research_keywords, rp.reviewer_status,
               ra.application_id, ra.orcid, ra.credential_summary, ra.years_experience, ra.application_status`,
    [session.personId]
  );
  return NextResponse.json({ profile: result.rows[0] || null });
}

export async function POST(request: Request) {
  const session = await getSession();
  if (!session) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const body = await request.json();
  const bio = String(body.bio || '').trim();
  const researchKeywords = String(body.researchKeywords || '').trim();
  const credentialSummary = String(body.credentialSummary || '').trim();
  const topicIds = Array.isArray(body.expertiseTopicIds) ? body.expertiseTopicIds.map(Number).filter(Number.isInteger) : [];
  if (!bio || !researchKeywords || !credentialSummary || topicIds.length === 0) {
    return NextResponse.json({ error: 'Bio, research keywords, credential summary, and at least one expertise topic are required.' }, { status: 400 });
  }

  const client = await getClient();
  try {
    await client.query('BEGIN');
    await client.query(
      `INSERT INTO REVIEWER_PROFILES (person_id, bio, research_keywords, reviewer_status)
       VALUES ($1, $2, $3, 'unavailable')
       ON CONFLICT (person_id) DO UPDATE SET bio = EXCLUDED.bio, research_keywords = EXCLUDED.research_keywords`,
      [session.personId, bio, researchKeywords]
    );
    const existing = await client.query(
      `SELECT application_id, application_status FROM REVIEWER_APPLICATIONS
        WHERE person_id = $1 ORDER BY submitted_at DESC LIMIT 1`,
      [session.personId]
    );
    if (!existing.rowCount || existing.rows[0].application_status === 'rejected' || existing.rows[0].application_status === 'withdrawn') {
      await client.query(
        `INSERT INTO REVIEWER_APPLICATIONS (person_id, bio, research_keywords, orcid, credential_summary, years_experience)
         VALUES ($1, $2, $3, NULLIF($4, ''), $5, $6)`,
        [session.personId, bio, researchKeywords, String(body.orcid || '').trim(), credentialSummary, body.yearsExperience ? Number(body.yearsExperience) : null]
      );
    } else if (existing.rows[0].application_status === 'pending') {
      await client.query(
        `UPDATE REVIEWER_APPLICATIONS
            SET bio = $2, research_keywords = $3, orcid = NULLIF($4, ''), credential_summary = $5,
                years_experience = $6, updated_at = NOW()
          WHERE application_id = $1`,
        [existing.rows[0].application_id, bio, researchKeywords, String(body.orcid || '').trim(), credentialSummary, body.yearsExperience ? Number(body.yearsExperience) : null]
      );
    }
    await client.query('DELETE FROM REVIEWER_TOPICS WHERE reviewer_person_id = $1', [session.personId]);
    for (const topicId of topicIds) {
      await client.query(
        `INSERT INTO REVIEWER_TOPICS (reviewer_person_id, topic_id, expertise_level)
         VALUES ($1, $2, $3)`,
        [session.personId, topicId, Math.min(5, Math.max(1, Number(body.expertiseLevels?.[topicId] || 3)))]
      );
    }
    await client.query('COMMIT');
    return NextResponse.json({ success: true, message: 'Reviewer application saved for chair review.' });
  } catch (error: any) {
    await client.query('ROLLBACK');
    return NextResponse.json({ error: error.message || 'Could not save reviewer profile.' }, { status: 400 });
  } finally {
    client.release();
  }
}
