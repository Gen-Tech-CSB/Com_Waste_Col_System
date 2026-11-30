const { all, one } = require('../db/call');

exports.create = async (d) => (await one(
  'SELECT fn_report_create($1::int, $2::int, $3::text, $4::text, $5::text, $6::numeric, $7::numeric, $8::text[]) AS id',
  [d.userId, d.areaId, d.category, d.description, d.locationNote ?? null,
   d.latitude ?? null, d.longitude ?? null, d.photoPaths])).id;

exports.findById = (id) => one('SELECT * FROM fn_report_get($1::int)', [id]);

const FILTER = '$1::int, $2::text, $3::text, $4::int, $5::text';

exports.list = async ({ userId = null, status = null, category = null, areaId = null, q = null, limit, offset }) => {
  const filters = [userId, status, category, areaId, q];
  const rows = await all(`SELECT * FROM fn_reports_list(${FILTER}, $6::int, $7::int)`, [...filters, limit, offset]);
  const total = await one(`SELECT fn_reports_count(${FILTER}) AS n`, filters);
  return { rows, total: total.n };
};

exports.changeStatus = async (id, status, remarks, adminId) => {
  const { r } = await one('SELECT fn_report_change_status($1::int, $2::text, $3::text, $4::int) AS r',
    [id, status, remarks ?? null, adminId]);
  if (r === 'not_found') return { notFound: true };
  if (r.startsWith('invalid:')) return { invalid: true, from: r.slice(8) };
  return { ok: true };
};

exports.assign = async (id, collectorId, adminId) => {
  const { r } = await one('SELECT fn_report_assign($1::int, $2::int, $3::int) AS r', [id, collectorId, adminId]);
  if (r === 'not_found') return { notFound: true };
  if (r.startsWith('closed:')) return { closed: true, status: r.slice(7) };
  if (r === 'bad_collector') return { badCollector: true };
  return { ok: true };
};