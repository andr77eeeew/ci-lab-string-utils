-- v04. Інтеграція з даними розбору: добова теплова енергія району (heat_reading)
-- і середньодобова концентрація PM2.5 того самого району (mv_daily_district, q07).
-- corr() - коефіцієнт кореляції Пірсона за добами листопада 2025 р.
SET client_encoding = 'UTF8';
SET search_path TO airq, public;
WITH heat_day AS (
  SELECT s.district_id,
         (r.measured_at AT TIME ZONE 'Europe/Kyiv')::date AS day,
         sum(r.q) / 1000 AS heat_mwh
  FROM heat_reading r
  JOIN heat_substation s USING (substation_id)
  GROUP BY s.district_id, day
)
SELECT m.name                                   AS district,
       count(*)                                 AS days,
       round(avg(h.heat_mwh), 2)                AS heat_mwh_day,
       round(avg(m.avg_value)::numeric, 1)      AS pm25_day,
       round(corr(h.heat_mwh, m.avg_value)::numeric, 2) AS r
FROM heat_day h
JOIN mv_daily_district m
  ON m.district_id = h.district_id
 AND m.day = h.day
 AND m.pollutant_code = 'PM2.5'
GROUP BY m.name
ORDER BY r DESC;

-- Те саме для міста загалом: сума тепла всіх районів і середнє PM2.5 за добу
WITH city_day AS (
  SELECT h.day, sum(h.heat_mwh) AS heat_mwh, avg(m.avg_value) AS pm25
  FROM (SELECT s.district_id,
               (r.measured_at AT TIME ZONE 'Europe/Kyiv')::date AS day,
               sum(r.q) / 1000 AS heat_mwh
        FROM heat_reading r
        JOIN heat_substation s USING (substation_id)
        GROUP BY s.district_id, day) AS h
  JOIN mv_daily_district m
    ON m.district_id = h.district_id AND m.day = h.day AND m.pollutant_code = 'PM2.5'
  GROUP BY h.day
)
SELECT count(*) AS days,
       round(corr(heat_mwh, pm25)::numeric, 2) AS r_city,
       round(avg(heat_mwh) FILTER (WHERE day = '2025-11-18'), 2) AS heat_warm_day,
       round(avg(heat_mwh) FILTER (WHERE day <> '2025-11-18'), 2) AS heat_other_days
FROM city_day;
