const { all, one } = require('../db/call');

exports.findByEmail = (email) => one('SELECT * FROM fn_user_find_by_email($1::text)', [email]);

exports.findById = (id) => one('SELECT * FROM fn_user_find_by_id($1::int)', [id]);

exports.create = ({ full_name, email, password_hash, area_id, phone }) =>
  one('SELECT * FROM fn_user_create($1::text, $2::text, $3::text, $4::int, $5::text)',
    [full_name, email, password_hash, area_id ?? null, phone ?? null]);

exports.listCollectors = () => all('SELECT * FROM fn_list_collectors()');