import { NextResponse } from 'next/server';
import { getSession } from '@/lib/auth';
import { query } from '@/lib/db';
import { readFile } from 'fs/promises';
import path from 'path';

export const runtime = 'nodejs';

export async function GET(
  _request: Request,
  { params }: { params: Promise<{ id: string }> }
) {
  const session = await getSession();
  if (!session) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const paperId = Number((await params).id);
  if (!Number.isInteger(paperId)) return NextResponse.json({ error: 'Invalid paper ID' }, { status: 400 });

  const result = await query(
    `SELECT pf.storage_key, pf.original_file_name, pf.mime_type,
            (EXISTS (SELECT 1 FROM PAPER_AUTHORS pa WHERE pa.paper_id = p.paper_id AND pa.author_person_id = $2)
             OR EXISTS (SELECT 1 FROM REVIEW_ASSIGNMENTS ra WHERE ra.paper_id = p.paper_id AND ra.reviewer_person_id = $2 AND ra.assignment_status <> 'revoked')
             OR $3 IN ('admin', 'chair')) AS can_download
       FROM PAPER_FILES pf
       JOIN PAPERS p ON p.paper_id = pf.paper_id
      WHERE pf.paper_id = $1`,
    [paperId, session.personId, session.role]
  );

  if (result.rowCount === 0) return NextResponse.json({ error: 'Manuscript not found' }, { status: 404 });
  if (!result.rows[0].can_download) return NextResponse.json({ error: 'You do not have access to this manuscript.' }, { status: 403 });

  try {
    const uploadRoot = process.env.SCHOLARLY_UPLOAD_DIR || path.join(process.cwd(), 'storage', 'papers');
    const file = await readFile(path.join(uploadRoot, result.rows[0].storage_key));
    return new NextResponse(new Uint8Array(file), {
      headers: {
        'Content-Type': result.rows[0].mime_type,
        'Content-Disposition': `attachment; filename="${result.rows[0].original_file_name.replace(/[^a-zA-Z0-9._-]/g, '_')}"`,
        'Content-Length': String(file.length),
      },
    });
  } catch {
    return NextResponse.json({ error: 'Stored manuscript file is unavailable.' }, { status: 404 });
  }
}
