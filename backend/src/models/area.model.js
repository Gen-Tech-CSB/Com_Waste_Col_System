const { all } = require('../db/call');

exports.listAll = () => all('SELECT * FROM fn_areas_list()');