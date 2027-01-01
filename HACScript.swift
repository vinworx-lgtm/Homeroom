/// JavaScript that reads grades from Home Access Center. Edit here if grades do not show.
let hacScript = #"""
// Runs inside the signed-in Home Access Center page. Returns JSON, or SIGNED_OUT.
const address = root + 'Content/Student/Assignments.aspx';
async function page(options) {
  const r = await fetch(address, options);
  if (!r.ok) throw new Error('error ' + r.status);
  return new DOMParser().parseFromString(await r.text(), 'text/html');
}
let doc = await page();
if (doc.querySelector('input[type="password"]')) return 'SIGNED_OUT';

// Another marking period is loaded by resubmitting the page's own form.
let select = doc.querySelector('select[id*="ddlReportCardRuns"]');
const current = select ? (select.querySelector('option[selected]') || {}).value || '' : '';
if (select && period && period !== current) {
  const form = new URLSearchParams();
  doc.querySelectorAll('input[type="hidden"], input[type="text"]').forEach(i => {
    if (i.name) form.set(i.name, i.getAttribute('value') || '');
  });
  doc.querySelectorAll('select').forEach(s => {
    const o = s.querySelector('option[selected]') || s.querySelector('option');
    if (s.name && o) form.set(s.name, o.getAttribute('value') || '');
  });
  form.set(select.name, period);
  form.set('__EVENTTARGET', select.name.replace('ddlReportCardRuns', 'btnRefreshView'));
  doc = await page({method: 'POST', body: form});
  if (doc.querySelector('input[type="password"]')) return 'SIGNED_OUT';
  select = doc.querySelector('select[id*="ddlReportCardRuns"]');
}
const periods = select ? [...select.querySelectorAll('option')]
  .map(o => ({value: o.getAttribute('value') || '', text: o.textContent.trim()}))
  .filter(o => /^\d/.test(o.value))
  .map(o => ({value: o.value, label: /^\d+$/.test(o.text) ? 'MP' + o.text : o.text})) : [];

const clean = el => (el ? el.textContent.replace(/\s+/g, ' ').trim() : '');
const number = text => {
  const n = parseFloat(String(text).replace(/[,%]/g, ''));
  return Number.isFinite(n) ? n : null;
};

// Turns a HAC table into objects keyed by its own column titles.
function rows(table) {
  if (!table) return [];
  const head = [...table.querySelectorAll('.sg-asp-table-header-row td, .sg-asp-table-header-row th')].map(clean);
  return [...table.querySelectorAll('.sg-asp-table-data-row')].map(tr => {
    const cells = [...tr.children].map(clean);
    return Object.fromEntries(head.map((h, i) => [h.toLowerCase(), cells[i] || '']));
  });
}

const courses = [...doc.querySelectorAll('.AssignmentClass')].map(block => {
  const average = clean(block.querySelector('.sg-header-heading.sg-right')).match(/-?\d+(\.\d+)?/);
  const assignmentTable = block.querySelector('table[id*="CourseAssignments"]');
  const categoryTable = block.querySelector('table[id*="CourseCategories"]');
  return {
    name: clean(block.querySelector('a.sg-header-heading')),
    average: average ? Number(average[0]) : null,
    assignments: rows(assignmentTable).map(r => ({
      name: (r['assignment'] || '').replace(/\s*\*$/, ''),
      category: r['category'] || '',
      due: r['date due'] || '',
      score: r['score'] || '',
      total: r['total points'] || ''
    })),
    categories: rows(categoryTable).map(r => ({
      name: r['category'] || '',
      points: number(r["student's points"]),
      max: number(r['maximum points']),
      weight: number(r['category weight'])
    })).filter(c => c.name && c.points !== null && c.max !== null && c.weight !== null)
  };
});

// An empty list usually means the page layout differs; don't wipe saved grades.
if (courses.length === 0 && !period) throw new Error('No classes found on the page.');
return JSON.stringify({periods, period: period || current, courses});
"""#
