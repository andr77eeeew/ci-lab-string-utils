-- v02. Добовий профіль потужності: середнє Q (у % номіналу) за годиною доби
-- окремо для ІТП з погодозалежним регулятором і без нього (агрегування з FILTER).
SET client_encoding = 'UTF8';
SET search_path TO airq, public;
SELECT extract(hour FROM r.measured_at AT TIME ZONE 'Europe/Kyiv')::int AS hour,
       round(avg(100 * r.q / s.nominal_kw) FILTER (WHERE s.is_automated), 1)     AS auto_pct,
       round(avg(100 * r.q / s.nominal_kw) FILTER (WHERE NOT s.is_automated), 1) AS manual_pct,
       round(avg(r.t_sup) FILTER (WHERE s.is_automated), 1)                       AS auto_t_sup,
       round(avg(r.t_sup) FILTER (WHERE NOT s.is_automated), 1)                   AS manual_t_sup
FROM heat_reading r
JOIN heat_substation s USING (substation_id)
GROUP BY hour
ORDER BY hour;
