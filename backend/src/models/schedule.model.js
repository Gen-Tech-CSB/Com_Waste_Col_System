const { all, one } = require('../db/call');

exports.list = ({ areaId = null, activeOnly = false }) =>
  all('SELECT * FROM fn_schedules_list($1::int, $2::boolean)', [areaId, activeOnly]);

exports.createMany = (areaIds, d) =>
  all('SELECT * FROM fn_schedules_create_many($1::int[], $2::int, $3::time, $4::time, $5::text[], $6::boolean)',
    [areaIds, d.day_of_week, d.start_time, d.end_time, d.waste_types, d.is_active ?? true]);

exports.update = (id, d) =>
  one('SELECT * FROM fn_schedule_update($1::int, $2::int, $3::int, $4::time, $5::time, $6::text[], $7::boolean)',
    [id, d.area_id, d.day_of_week, d.start_time, d.end_time, d.waste_types, d.is_active ?? true]);

exports.remove = async (id) => (await one('SELECT fn_schedule_delete($1::int) AS ok', [id])).ok;