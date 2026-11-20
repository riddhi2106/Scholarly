'use client';

import { useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import { ShieldCheck, Users, FileText, WandSparkles, CheckCircle2, AlertCircle } from 'lucide-react';

export default function ChairDeskPage() {
  const router = useRouter();
  const [data, setData] = useState<any>({ conferences: [], papers: [], applications: [], reviewers: [] });
  const [session, setSession] = useState<any>(null);
  const [loading, setLoading] = useState(true);
  const [message, setMessage] = useState('');
  const [error, setError] = useState('');
  const [selectedConference, setSelectedConference] = useState('');

  const load = async () => {
    const auth = await fetch('/api/auth/session').then((res) => res.json());
    if (!auth.authenticated) { router.push('/login'); return; }
    if (auth.user.role !== 'chair' && auth.user.role !== 'admin') { router.push('/dashboard'); return; }
    setSession(auth.user);
    const response = await fetch('/api/chair');
    const result = await response.json();
    if (!response.ok) setError(result.error || 'Could not load chair desk.');
    else {
      setData(result);
      if (!selectedConference && result.conferences[0]) setSelectedConference(String(result.conferences[0].conference_id));
    }
    setLoading(false);
  };

  useEffect(() => { load().catch(() => setError('Could not load chair desk.')); }, []);

  const action = async (payload: any, successMessage: string) => {
    setError(''); setMessage('');
    const response = await fetch('/api/chair', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) });
    const result = await response.json();
    if (!response.ok) setError(result.error || 'Action failed.');
    else { setMessage(successMessage); await load(); }
  };

  if (loading) return <div className="py-24 text-center text-gray-500 font-serif text-lg">Opening chair control desk...</div>;

  const pendingApplications = data.applications.filter((application: any) => application.application_status === 'pending');
  const totalPapers = data.conferences.reduce((sum: number, conference: any) => sum + Number(conference.paper_count), 0);

  return (
    <div className="max-w-7xl mx-auto space-y-8 pb-16">
      <div className="bg-black text-white p-7 sm:p-9 flex flex-col lg:flex-row lg:items-end justify-between gap-6">
        <div>
          <span className="inline-flex items-center gap-2 text-[10px] font-bold uppercase tracking-[0.2em] text-red-300"><ShieldCheck className="h-4 w-4" />Programme Chair Authority</span>
          <h1 className="text-4xl sm:text-5xl font-serif font-black mt-3">Chair Control Desk</h1>
          <p className="text-sm text-gray-300 mt-2 max-w-2xl">{session?.fullName} has full authority over reviewer vetting, conflict-aware assignment, manuscript decisions, and conference review operations.</p>
        </div>
        <div className="text-right text-xs text-gray-300"><div className="text-3xl font-black text-white">{data.conferences.length}</div>managed conference{data.conferences.length === 1 ? '' : 's'}</div>
      </div>

      {message && <div className="flex items-center gap-2 border border-emerald-300 bg-emerald-50 p-3 text-xs text-emerald-900"><CheckCircle2 className="h-4 w-4" />{message}</div>}
      {error && <div className="flex items-center gap-2 border border-red-300 bg-red-50 p-3 text-xs text-red-900"><AlertCircle className="h-4 w-4" />{error}</div>}

      <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
        {[
          ['Conferences', data.conferences.length, ShieldCheck],
          ['Papers in pipeline', totalPapers, FileText],
          ['Pending reviewer applications', pendingApplications.length, Users],
          ['Active reviewer memberships', data.reviewers.length, CheckCircle2],
        ].map(([label, value, Icon]: any) => <div key={label} className="border border-gray-300 bg-white p-4"><Icon className="h-4 w-4 text-[#c8102e]" /><div className="text-2xl font-black mt-2">{value}</div><div className="text-[10px] font-bold uppercase tracking-wider text-gray-500 mt-1">{label}</div></div>)}
      </div>

      <section className="space-y-4">
        <div className="flex items-end justify-between border-b-2 border-black pb-3"><div><span className="text-[10px] font-bold uppercase tracking-widest text-gray-500">Operations</span><h2 className="text-2xl font-serif font-bold">Paper assignment & decisions</h2></div><select value={selectedConference} onChange={(e) => setSelectedConference(e.target.value)} className="border border-gray-300 p-2 text-xs bg-white">{data.conferences.map((c: any) => <option key={c.conference_id} value={c.conference_id}>{c.acronym} {c.year}</option>)}</select></div>
        <div className="border border-gray-300 divide-y divide-gray-200">
          {data.papers.filter((paper: any) => !selectedConference || String(paper.conference_id) === selectedConference).map((paper: any) => <article key={paper.paper_id} className="p-5 flex flex-col lg:flex-row lg:items-center justify-between gap-4">
            <div className="min-w-0"><div className="flex items-center gap-2 text-[10px] font-bold uppercase tracking-wider text-gray-500"><span>#{paper.paper_id}</span><span>•</span><span>{paper.submission_status}</span></div><h3 className="font-serif font-bold text-lg mt-1 truncate">{paper.title}</h3><p className="text-xs text-gray-600 mt-1">{paper.reviews_received}/{paper.assignments_made} reviews received · {paper.avg_score ? `average ${paper.avg_score}` : 'not yet scored'} · {paper.conflicts_recorded} conflicts recorded</p></div>
            <div className="flex flex-wrap items-center gap-2 shrink-0"><a href={`/api/papers/${paper.paper_id}/file`} className="border border-gray-300 px-3 py-2 text-[10px] font-bold uppercase tracking-wider hover:bg-gray-50">Manuscript</a><button onClick={() => action({ action: 'assign', paperId: paper.paper_id, reviewerCount: 3, dueInDays: 30 }, `Assignment run completed for paper #${paper.paper_id}.`)} className="inline-flex items-center gap-1.5 bg-black text-white px-3 py-2 text-[10px] font-bold uppercase tracking-wider hover:bg-gray-800"><WandSparkles className="h-3.5 w-3.5" />Auto-assign 3</button><select defaultValue="" onChange={(e) => e.target.value && action({ action: 'decision', paperId: paper.paper_id, outcome: e.target.value, rationale: 'Chair decision recorded from control desk.' }, `Decision saved for paper #${paper.paper_id}.`)} className="border border-gray-300 px-2 py-2 text-[10px] font-bold uppercase tracking-wider bg-white"><option value="">Decision…</option><option value="accept">Accept</option><option value="reject">Reject</option><option value="major_revision">Major revision</option><option value="minor_revision">Minor revision</option></select></div>
          </article>)}
          {data.papers.filter((paper: any) => !selectedConference || String(paper.conference_id) === selectedConference).length === 0 && <div className="p-10 text-center text-sm text-gray-500">No papers in this conference yet.</div>}
        </div>
      </section>

      <section className="space-y-4">
        <div className="border-b-2 border-black pb-3"><span className="text-[10px] font-bold uppercase tracking-widest text-gray-500">Quality gate</span><h2 className="text-2xl font-serif font-bold">Reviewer applications</h2><p className="text-xs text-gray-600 mt-1">Approve evidence-backed reviewers, then enroll them in the conference where they should receive matched work.</p></div>
        <div className="grid lg:grid-cols-2 gap-4">
          {pendingApplications.map((application: any) => <article key={application.application_id} className="border border-gray-300 bg-white p-5 space-y-3"><div className="flex items-start justify-between gap-3"><div><h3 className="font-serif font-bold text-lg">{application.full_name}</h3><p className="text-xs text-gray-500">{application.email} · {application.years_experience || 0} years experience</p></div><span className="text-[10px] font-bold uppercase tracking-wider bg-amber-100 border border-amber-300 px-2 py-1">Pending</span></div><p className="text-xs text-gray-700 leading-relaxed">{application.bio}</p><p className="text-xs"><strong>Keywords:</strong> {application.research_keywords}</p><p className="text-xs"><strong>Credentials:</strong> {application.credential_summary}</p><div className="flex flex-wrap gap-1">{(application.expertise || []).map((topic: any) => <span key={topic.topic_id} className="text-[10px] border border-gray-300 px-2 py-1">{topic.topic_name} · {topic.expertise_level}/5</span>)}</div><div className="flex gap-2 pt-2"><button onClick={() => action({ action: 'application', applicationId: application.application_id, status: 'approved', conferenceId: selectedConference, maxActiveAssignments: 6 }, `Approved ${application.full_name} as a reviewer.`)} className="bg-emerald-700 text-white px-3 py-2 text-[10px] font-bold uppercase tracking-wider">Approve & enroll</button><button onClick={() => action({ action: 'application', applicationId: application.application_id, status: 'rejected' }, 'Reviewer application rejected.')} className="border border-red-300 text-red-700 px-3 py-2 text-[10px] font-bold uppercase tracking-wider">Reject</button></div></article>)}
          {pendingApplications.length === 0 && <div className="border border-dashed border-gray-300 p-10 text-center text-sm text-gray-500 lg:col-span-2">No pending reviewer applications.</div>}
        </div>
      </section>

      <section className="space-y-4"><div className="border-b-2 border-black pb-3"><span className="text-[10px] font-bold uppercase tracking-widest text-gray-500">Matching pool</span><h2 className="text-2xl font-serif font-bold">Reviewer load & expertise</h2></div><div className="border border-gray-300 divide-y divide-gray-200">{data.reviewers.slice(0, 30).map((reviewer: any) => <div key={`${reviewer.conference_id}-${reviewer.person_id}`} className="p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-2 text-xs"><div><strong>{reviewer.full_name}</strong><span className="text-gray-500 ml-2">{reviewer.email}</span><div className="text-gray-500 mt-1">{(reviewer.expertise || []).map((topic: any) => `${topic.topic_name} (${topic.expertise_level}/5)`).join(' · ')}</div></div><div className="text-right"><span className="font-bold">{reviewer.current_load}/{reviewer.max_active_assignments || '∞'}</span><span className="block text-[10px] uppercase tracking-wider text-gray-500">active assignments · {reviewer.reviewer_status}</span></div></div>)}{data.reviewers.length === 0 && <div className="p-10 text-center text-sm text-gray-500">No active reviewer memberships yet.</div>}</div></section>
    </div>
  );
}
