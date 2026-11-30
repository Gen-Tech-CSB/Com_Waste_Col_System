const pool = require('./pool');

// all = tanang rows, one = unang row (o undefined)
exports.all = async (sql, params = []) => (await pool.query(sql, params)).rows;
exports.one = async (sql, params = []) => (await pool.query(sql, params)).rows[0];