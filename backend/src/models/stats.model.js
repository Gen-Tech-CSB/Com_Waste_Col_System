const { one } = require('../db/call');

exports.summary = async () => (await one('SELECT fn_stats_summary() AS data')).data;