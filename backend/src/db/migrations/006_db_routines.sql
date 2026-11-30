-- ===== VIEWS (saved SELECT queries) =====

CREATE OR REPLACE VIEW v_users_public AS
SELECT id, full_name, email, role, area_id, phone FROM users;

CREATE OR REPLACE VIEW v_areas AS
SELECT a.id, a.name AS area_name, b.id AS barangay_id, b.name AS barangay_name
FROM areas a JOIN barangays b ON b.id = a.barangay_id;

CREATE OR REPLACE VIEW v_schedules AS
SELECT s.id, s.area_id, s.day_of_week, s.start_time, s.end_time, s.waste_types,
       s.is_active, s.created_at, a.name AS area_name, b.name AS barangay_name
FROM collection_schedules s
JOIN areas a ON a.id = s.area_id
JOIN barangays b ON b.id = a.barangay_id;

CREATE OR REPLACE VIEW v_reports_list AS
SELECT r.id, r.reference_no, r.user_id, r.category, r.status, r.description,
       r.area_id, a.name AS area_name, b.name AS barangay_name,
       u.full_name AS reporter_name, r.assigned_to, c.full_name AS assigned_to_name,
       r.created_at, r.updated_at,
       (SELECT COUNT(*)::int FROM report_photos p WHERE p.report_id = r.id) AS photo_count,
       (SELECT p.file_path FROM report_photos p WHERE p.report_id = r.id ORDER BY p.id LIMIT 1) AS first_photo
FROM reports r
JOIN users u ON u.id = r.user_id
JOIN areas a ON a.id = r.area_id
JOIN barangays b ON b.id = a.barangay_id
LEFT JOIN users c ON c.id = r.assigned_to;

CREATE OR REPLACE VIEW v_report_details AS
SELECT r.id, r.reference_no, r.user_id, u.full_name AS reporter_name,
       r.area_id, a.name AS area_name, b.name AS barangay_name,
       r.category, r.description, r.location_note,
       r.latitude::float8 AS latitude, r.longitude::float8 AS longitude,
       r.status, r.assigned_to, c.full_name AS assigned_to_name,
       r.created_at, r.updated_at,
       COALESCE((SELECT json_agg(p.file_path ORDER BY p.id)
                 FROM report_photos p WHERE p.report_id = r.id), '[]'::json) AS photos,
       COALESCE((SELECT json_agg(json_build_object(
                   'status', h.status, 'remarks', h.remarks,
                   'changed_by_name', hu.full_name, 'changed_at', h.changed_at) ORDER BY h.id)
                 FROM report_status_history h
                 LEFT JOIN users hu ON hu.id = h.changed_by
                 WHERE h.report_id = r.id), '[]'::json) AS history
FROM reports r
JOIN users u ON u.id = r.user_id
JOIN areas a ON a.id = r.area_id
JOIN barangays b ON b.id = a.barangay_id
LEFT JOIN users c ON c.id = r.assigned_to;

CREATE OR REPLACE VIEW v_runs AS
SELECT cr.id, cr.schedule_id, cr.run_date::text AS run_date, cr.status, cr.reason, cr.marked_at,
       mu.full_name AS marked_by_name, s.area_id, a.name AS area_name, b.name AS barangay_name,
       s.start_time, s.end_time, s.waste_types
FROM collection_runs cr
JOIN collection_schedules s ON s.id = cr.schedule_id
JOIN areas a ON a.id = s.area_id
JOIN barangays b ON b.id = a.barangay_id
LEFT JOIN users mu ON mu.id = cr.marked_by;

-- ===== FUNCTIONS: users ug areas =====

CREATE OR REPLACE FUNCTION fn_user_find_by_email(p_email text)
RETURNS SETOF users LANGUAGE sql STABLE AS $$
  SELECT * FROM users WHERE email = lower(p_email);
$$;

CREATE OR REPLACE FUNCTION fn_user_find_by_id(p_id int)
RETURNS SETOF v_users_public LANGUAGE sql STABLE AS $$
  SELECT * FROM v_users_public WHERE id = p_id;
$$;

CREATE OR REPLACE FUNCTION fn_user_create(p_full_name text, p_email text, p_password_hash text,
                                          p_area_id int, p_phone text)
RETURNS SETOF v_users_public LANGUAGE plpgsql AS $$
DECLARE v_id int;
BEGIN
  INSERT INTO users (full_name, email, password_hash, area_id, phone)
  VALUES (p_full_name, lower(p_email), p_password_hash, p_area_id, p_phone)
  RETURNING id INTO v_id;
  RETURN QUERY SELECT * FROM v_users_public WHERE id = v_id;
END;
$$;

CREATE OR REPLACE FUNCTION fn_list_collectors()
RETURNS TABLE (id int, full_name text, email text) LANGUAGE sql STABLE AS $$
  SELECT u.id, u.full_name::text, u.email::text
  FROM users u WHERE u.role = 'collector' ORDER BY u.full_name;
$$;

CREATE OR REPLACE FUNCTION fn_areas_list()
RETURNS SETOF v_areas LANGUAGE sql STABLE AS $$
  SELECT * FROM v_areas ORDER BY barangay_name, area_name;
$$;

-- ===== FUNCTIONS: schedules =====

CREATE OR REPLACE FUNCTION fn_schedules_list(p_area_id int, p_active_only boolean)
RETURNS SETOF v_schedules LANGUAGE sql STABLE AS $$
  SELECT * FROM v_schedules
  WHERE (p_area_id IS NULL OR area_id = p_area_id)
    AND (p_active_only = false OR is_active)
  ORDER BY day_of_week, start_time, area_name;
$$;

-- Usa ka INSERT: kung naay mo-fail, walay ma-save (all-or-nothing)
CREATE OR REPLACE FUNCTION fn_schedules_create_many(p_area_ids int[], p_day int, p_start time,
                                                    p_end time, p_waste text[], p_active boolean)
RETURNS SETOF collection_schedules LANGUAGE sql AS $$
  WITH ins AS (
    INSERT INTO collection_schedules (area_id, day_of_week, start_time, end_time, waste_types, is_active)
    SELECT t.area_id, p_day, p_start, p_end, p_waste, p_active FROM unnest(p_area_ids) AS t(area_id)
    RETURNING *
  ) SELECT * FROM ins;
$$;

CREATE OR REPLACE FUNCTION fn_schedule_update(p_id int, p_area_id int, p_day int, p_start time,
                                              p_end time, p_waste text[], p_active boolean)
RETURNS SETOF collection_schedules LANGUAGE sql AS $$
  WITH upd AS (
    UPDATE collection_schedules
    SET area_id = p_area_id, day_of_week = p_day, start_time = p_start, end_time = p_end,
        waste_types = p_waste, is_active = p_active
    WHERE id = p_id RETURNING *
  ) SELECT * FROM upd;
$$;

CREATE OR REPLACE FUNCTION fn_schedule_delete(p_id int)
RETURNS boolean LANGUAGE sql AS $$
  WITH d AS (DELETE FROM collection_schedules WHERE id = p_id RETURNING id)
  SELECT EXISTS (SELECT 1 FROM d);
$$;

-- ===== FUNCTIONS: reports =====

CREATE OR REPLACE FUNCTION fn_report_create(p_user_id int, p_area_id int, p_category text,
                                            p_description text, p_location_note text,
                                            p_latitude numeric, p_longitude numeric, p_photos text[])
RETURNS int LANGUAGE plpgsql AS $$
DECLARE v_id int;
BEGIN
  INSERT INTO reports (user_id, area_id, category, description, location_note, latitude, longitude)
  VALUES (p_user_id, p_area_id, p_category::report_category, p_description,
          p_location_note, p_latitude, p_longitude)
  RETURNING id INTO v_id;

  INSERT INTO report_photos (report_id, file_path)
  SELECT v_id, unnest(p_photos);

  INSERT INTO report_status_history (report_id, status, remarks, changed_by)
  VALUES (v_id, 'submitted', 'Report submitted', p_user_id);

  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION fn_report_get(p_id int)
RETURNS SETOF v_report_details LANGUAGE sql STABLE AS $$
  SELECT * FROM v_report_details WHERE id = p_id;
$$;

CREATE OR REPLACE FUNCTION fn_reports_list(p_user_id int, p_status text, p_category text,
                                           p_area_id int, p_q text, p_limit int, p_offset int)
RETURNS SETOF v_reports_list LANGUAGE sql STABLE AS $$
  SELECT * FROM v_reports_list
  WHERE (p_user_id IS NULL OR user_id = p_user_id)
    AND (p_status IS NULL OR status = p_status::report_status)
    AND (p_category IS NULL OR category = p_category::report_category)
    AND (p_area_id IS NULL OR area_id = p_area_id)
    AND (p_q IS NULL OR reference_no ILIKE '%' || p_q || '%'
         OR description ILIKE '%' || p_q || '%'
         OR reporter_name ILIKE '%' || p_q || '%')
  ORDER BY created_at DESC, id DESC
  LIMIT p_limit OFFSET p_offset;
$$;

CREATE OR REPLACE FUNCTION fn_reports_count(p_user_id int, p_status text, p_category text,
                                            p_area_id int, p_q text)
RETURNS int LANGUAGE sql STABLE AS $$
  SELECT COUNT(*)::int FROM v_reports_list
  WHERE (p_user_id IS NULL OR user_id = p_user_id)
    AND (p_status IS NULL OR status = p_status::report_status)
    AND (p_category IS NULL OR category = p_category::report_category)
    AND (p_area_id IS NULL OR area_id = p_area_id)
    AND (p_q IS NULL OR reference_no ILIKE '%' || p_q || '%'
         OR description ILIKE '%' || p_q || '%'
         OR reporter_name ILIKE '%' || p_q || '%');
$$;

-- Nagbalik og: 'ok', 'not_found', o 'invalid:<karon nga status>'
CREATE OR REPLACE FUNCTION fn_report_change_status(p_id int, p_status text, p_remarks text, p_admin_id int)
RETURNS text LANGUAGE plpgsql AS $$
DECLARE
  v_from report_status;
  v_to report_status := p_status::report_status;
  v_ok boolean;
BEGIN
  SELECT status INTO v_from FROM reports WHERE id = p_id FOR UPDATE;
  IF NOT FOUND THEN RETURN 'not_found'; END IF;

  v_ok := CASE v_from
    WHEN 'submitted'    THEN v_to IN ('under_review', 'rejected')
    WHEN 'under_review' THEN v_to IN ('in_progress', 'resolved', 'rejected')
    WHEN 'in_progress'  THEN v_to IN ('resolved', 'rejected')
    ELSE false
  END;
  IF NOT v_ok THEN RETURN 'invalid:' || v_from::text; END IF;

  UPDATE reports SET status = v_to, updated_at = now() WHERE id = p_id;
  INSERT INTO report_status_history (report_id, status, remarks, changed_by)
  VALUES (p_id, v_to, p_remarks, p_admin_id);
  RETURN 'ok';
END;
$$;

-- Nagbalik og: 'ok', 'not_found', 'closed:<status>', o 'bad_collector'
CREATE OR REPLACE FUNCTION fn_report_assign(p_id int, p_collector_id int, p_admin_id int)
RETURNS text LANGUAGE plpgsql AS $$
DECLARE
  v_st report_status;
  v_name text;
BEGIN
  SELECT status INTO v_st FROM reports WHERE id = p_id FOR UPDATE;
  IF NOT FOUND THEN RETURN 'not_found'; END IF;
  IF v_st IN ('resolved', 'rejected') THEN RETURN 'closed:' || v_st::text; END IF;

  SELECT full_name INTO v_name FROM users WHERE id = p_collector_id AND role = 'collector';
  IF NOT FOUND THEN RETURN 'bad_collector'; END IF;

  UPDATE reports SET assigned_to = p_collector_id, updated_at = now() WHERE id = p_id;
  INSERT INTO report_status_history (report_id, status, remarks, changed_by)
  VALUES (p_id, v_st, 'Assigned to ' || v_name, p_admin_id);
  RETURN 'ok';
END;
$$;

-- ===== FUNCTIONS: stats =====

CREATE OR REPLACE FUNCTION fn_stats_summary()
RETURNS json LANGUAGE sql STABLE AS $$
  SELECT json_build_object(
    'total', COUNT(*),
    'by_status', json_build_object(
      'submitted',    COUNT(*) FILTER (WHERE status = 'submitted'),
      'under_review', COUNT(*) FILTER (WHERE status = 'under_review'),
      'in_progress',  COUNT(*) FILTER (WHERE status = 'in_progress'),
      'resolved',     COUNT(*) FILTER (WHERE status = 'resolved'),
      'rejected',     COUNT(*) FILTER (WHERE status = 'rejected')),
    'by_category', json_build_object(
      'missed_pickup',   COUNT(*) FILTER (WHERE category = 'missed_pickup'),
      'illegal_dumping', COUNT(*) FILTER (WHERE category = 'illegal_dumping'),
      'overflowing_bin', COUNT(*) FILTER (WHERE category = 'overflowing_bin'),
      'other',           COUNT(*) FILTER (WHERE category = 'other')),
    'unassigned_open', COUNT(*) FILTER (WHERE assigned_to IS NULL AND status NOT IN ('resolved', 'rejected'))
  ) FROM reports;
$$;

-- ===== FUNCTIONS: collection runs (oras sa Asia/Manila) =====

CREATE OR REPLACE FUNCTION fn_runs_ensure_today()
RETURNS void LANGUAGE sql AS $$
  INSERT INTO collection_runs (schedule_id, run_date)
  SELECT s.id, (now() AT TIME ZONE 'Asia/Manila')::date
  FROM collection_schedules s
  WHERE s.is_active AND s.day_of_week = EXTRACT(DOW FROM now() AT TIME ZONE 'Asia/Manila')::int
  ON CONFLICT (schedule_id, run_date) DO NOTHING;
$$;

CREATE OR REPLACE FUNCTION fn_runs_mark_overdue()
RETURNS void LANGUAGE sql AS $$
  UPDATE collection_runs cr SET status = 'missed'
  FROM collection_schedules s
  WHERE s.id = cr.schedule_id AND cr.status = 'pending'
    AND (cr.run_date + s.end_time) < (now() AT TIME ZONE 'Asia/Manila');
$$;

CREATE OR REPLACE FUNCTION fn_run_get(p_id int)
RETURNS SETOF v_runs LANGUAGE sql STABLE AS $$
  SELECT * FROM v_runs WHERE id = p_id;
$$;

CREATE OR REPLACE FUNCTION fn_runs_list(p_date date, p_status text, p_area_id int)
RETURNS SETOF v_runs LANGUAGE sql STABLE AS $$
  SELECT * FROM v_runs
  WHERE run_date = COALESCE(p_date, (now() AT TIME ZONE 'Asia/Manila')::date)::text
    AND (p_status IS NULL OR status = p_status::run_status)
    AND (p_area_id IS NULL OR area_id = p_area_id)
  ORDER BY barangay_name, area_name, start_time;
$$;

CREATE OR REPLACE FUNCTION fn_runs_for_area(p_area_id int, p_days int)
RETURNS SETOF v_runs LANGUAGE sql STABLE AS $$
  SELECT * FROM v_runs
  WHERE area_id = p_area_id
    AND run_date BETWEEN ((now() AT TIME ZONE 'Asia/Manila')::date - (p_days - 1))::text
                     AND (now() AT TIME ZONE 'Asia/Manila')::date::text
  ORDER BY run_date DESC, start_time;
$$;

-- Nagbalik og: 'ok', 'not_found', o 'already:<status>'
CREATE OR REPLACE FUNCTION fn_run_mark(p_id int, p_status text, p_reason text, p_user_id int)
RETURNS text LANGUAGE plpgsql AS $$
DECLARE v_cur text;
BEGIN
  UPDATE collection_runs
  SET status = p_status::run_status, reason = p_reason, marked_by = p_user_id, marked_at = now()
  WHERE id = p_id AND status IN ('pending', 'missed');
  IF FOUND THEN RETURN 'ok'; END IF;

  SELECT status::text INTO v_cur FROM collection_runs WHERE id = p_id;
  IF NOT FOUND THEN RETURN 'not_found'; END IF;
  RETURN 'already:' || v_cur;
END;
$$;