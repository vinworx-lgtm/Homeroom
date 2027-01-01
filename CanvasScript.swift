/// Reads Canvas using the signed-in web session.
let canvasScript = #"""
const headers = {Accept: 'application/json+canvas-string-ids'};
async function get(path, pages = 1) {
  let next = path, all = [];
  for (let i = 0; next && i < pages; i++) {
    const r = await fetch(next, {headers});
    if (r.status === 401) throw new Error('SIGNED_OUT');
    if (!r.ok) throw new Error('error ' + r.status);
    const body = JSON.parse((await r.text()).replace(/^while\(1\);/, ''));
    if (!Array.isArray(body)) return body;
    all = all.concat(body);
    const m = (r.headers.get('Link') || '').match(/<([^>]+)>;\s*rel="next"/);
    next = m ? m[1] : null;
  }
  return all;
}
// Extras may be turned off by a school; they shouldn't break the to-do list.
const optional = (path, fallback) => get(path).catch(() => fallback);
const date = d => d ? new Date(d).toISOString().replace(/\.\d+Z$/, 'Z') : null;
const link = u => u ? new URL(u, location.origin).href : null;

try {
  const planner = await get('/api/v1/planner/items?per_page=100&start_date=' + start, 10);
  const [me, cards, colors, stream, talks] = await Promise.all([
    optional('/api/v1/users/self', {}),
    optional('/api/v1/dashboard/dashboard_cards', []),
    optional('/api/v1/users/self/colors', {}),
    optional('/api/v1/users/self/activity_stream?per_page=50', []),
    optional('/api/v1/conversations?per_page=50', [])
  ]);
  const names = Object.fromEntries(cards.map(c => [String(c.id), c.shortName || c.originalName || '']));
  return JSON.stringify({
    name: me.short_name || me.name || '',
    courses: cards.map(c => ({
      id: String(c.id),
      name: names[String(c.id)],
      color: (colors.custom_colors || {})['course_' + c.id] || null,
      link: link(c.href || '/courses/' + c.id),
      unread: stream.filter(a => a.type === 'Announcement' && a.read_state === false && String(a.course_id) === String(c.id)).length
    })),
    items: planner
      .filter(p => ['assignment', 'quiz', 'discussion_topic', 'calendar_event'].includes(p.plannable_type) && p.plannable && p.plannable.title)
      .map(p => {
        const s = p.submissions || {}, o = p.planner_override;
        return {
          id: p.plannable_type + '-' + p.plannable_id,
          type: p.plannable_type,
          plannableId: String(p.plannable_id),
          overrideId: o ? String(o.id) : null,
          title: p.plannable.title,
          course: p.context_name || '',
          due: date(p.plannable_date),
          submitted: !!(s.submitted || s.graded),
          done: !!(o && o.marked_complete),
          missing: !!s.missing,
          link: link(p.html_url)
        };
      }),
    activity: stream.map(a => ({
      id: String(a.id),
      title: a.title || a.type || '',
      course: names[String(a.course_id)] || '',
      date: date(a.created_at),
      link: link(a.html_url),
      announcement: a.type === 'Announcement',
      type: a.type || 'Course update',
      detail: String(a.message || a.description || '').replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim()
    })),
    messages: talks.map(m => ({
      id: String(m.id),
      subject: m.subject || '(no subject)',
      preview: m.last_message || '',
      course: m.context_name || '',
      date: date(m.last_message_at),
      unread: m.workflow_state === 'unread'
    }))
  });
} catch (e) {
  if (e.message === 'SIGNED_OUT') return 'SIGNED_OUT';
  throw e;
}
"""#

/// Ticks or unticks a to-do item, the same as the checkbox in Canvas.
let completeScript = #"""
const token = (document.cookie.match(/(?:^|; )_csrf_token=([^;]+)/) || [])[1];
const r = await fetch('/api/v1/planner/overrides' + (overrideId ? '/' + overrideId : ''), {
  method: overrideId ? 'PUT' : 'POST',
  headers: {'Content-Type': 'application/json', Accept: 'application/json', 'X-CSRF-Token': decodeURIComponent(token || '')},
  body: JSON.stringify({plannable_type: type, plannable_id: plannableId, marked_complete: done})
});
if (r.status === 401) return 'SIGNED_OUT';
if (!r.ok) throw new Error('could not update the to-do (' + r.status + ')');
return 'OK';
"""#
