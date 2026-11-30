const { all, one } = require('../db/call');

exports.ensureToday = () => one('SELECT fn_runs_ensure_today()');

exports.markOverdue = () => one('SELECT fn_runs_mark_overdue()');

exports.findById = (id) => one('SELECT * FROM fn_run_get($1::int)', [id]);

exports.list = ({ date = null, status = null, areaId = null } = {}) =>
  all('SELECT * FROM fn_runs_list($1::date, $2::text, $3::int)', [date, status, areaId]);

exports.listForArea = (areaId, days = 7) =>
  all('SELECT * FROM fn_runs_for_area($1::int, $2::int)', [areaId, days]);

exports.mark = async (id, status, reason, userId) => {
  const { r } = await one('SELECT fn_run_mark($1::int, $2::text, $3::text, $4::int) AS r',
    [id, status, reason ?? null, userId]);
  if (r === 'ok') return { ok: true };
  if (r === 'not_found') return { notFound: true };
  return { already: r.slice(8) };
};