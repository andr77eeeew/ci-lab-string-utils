-- v05. Завдання варіанта 2.
-- (а) Добова теплова енергія кожного ІТП і питома енергія на 1 м² опалюваної площі
SET client_encoding = 'UTF8';
SET search_path TO airq, public;
WITH daily AS (
  SELECT r.substation_id,
         (r.measured_at AT TIME ZONE 'Europe/Kyiv')::date AS day,
         sum(r.q) AS e_kwh                      -- кВт × 1 год = кВт·год
  FROM heat_reading r
  GROUP BY r.substation_id, day
),
area AS (
  SELECT substation_id, sum(heated_area_m2) AS area_m2
  FROM building
  GROUP BY substation_id
)
SELECT s.code, s.nominal_kw, a.area_m2, s.is_automated,
       round(avg(d.e_kwh), 0)                    AS e_day_kwh,
       round(min(d.e_kwh), 0)                    AS e_day_min,
       round(max(d.e_kwh), 0)                    AS e_day_max,
       round(1000 * avg(d.e_kwh) / a.area_m2, 0) AS wh_per_m2_day,
       rank() OVER (ORDER BY avg(d.e_kwh) / a.area_m2 DESC) AS place
FROM daily d
JOIN heat_substation s USING (substation_id)
JOIN area a USING (substation_id)
GROUP BY s.code, s.nominal_kw, a.area_m2, s.is_automated
ORDER BY place;

-- (б) Епізоди «Q нижче 30 % номіналу» тривалістю щонайменше 3 год
-- (острови і проміжки, формула 6) і причина за витратою G
WITH low AS (
  SELECT r.substation_id, r.measured_at, r.q, r.g,
         r.measured_at - row_number() OVER (PARTITION BY r.substation_id
                                            ORDER BY r.measured_at)
                         * interval '1 hour' AS grp
  FROM heat_reading r
  JOIN heat_substation s USING (substation_id)
  WHERE r.q < 0.3 * s.nominal_kw
)
SELECT s.code,
       min(l.measured_at) AT TIME ZONE 'Europe/Kyiv'                       AS started,
       count(*)                                                            AS hours,
       round(100 * avg(l.q) / s.nominal_kw, 1)                             AS q_pct,
       round(avg(l.g), 2)                                                  AS g_avg,
       CASE WHEN avg(l.g) < 0.5 THEN 'зупинка насоса'
            ELSE 'низьке теплоспоживання' END                              AS cause
FROM low l
JOIN heat_substation s USING (substation_id)
GROUP BY s.code, s.nominal_kw, l.grp
HAVING count(*) >= 3
ORDER BY started, s.code;
