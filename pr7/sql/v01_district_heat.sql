-- v01. Теплопостачання районів за листопад 2025 р.: кількість ІТП і будинків,
-- опалювана площа, теплова енергія, питома енергія і середня потужність ІТП.
-- З'єднання district → heat_substation → building / heat_reading, групування і HAVING:
-- лишаються райони, де середня потужність ІТП перевищує 200 кВт.
SET client_encoding = 'UTF8';
SET search_path TO airq, public;
WITH area AS (            -- будинки і площа кожного ІТП
  SELECT substation_id, count(*) AS buildings, sum(heated_area_m2) AS area_m2
  FROM building
  GROUP BY substation_id
),
energy AS (               -- енергія і середня потужність кожного ІТП за місяць
  SELECT substation_id, sum(q) AS e_kwh, avg(q) AS q_avg
  FROM heat_reading
  WHERE measured_at >= '2025-11-01 00:00+02' AND measured_at < '2025-12-01 00:00+02'
  GROUP BY substation_id
)
SELECT d.name                                      AS district,
       count(*)                                    AS itp,
       sum(a.buildings)                            AS buildings,
       sum(a.area_m2)                              AS area_m2,
       round(sum(e.e_kwh) / 1000, 1)               AS energy_mwh,
       round(sum(e.e_kwh) / sum(a.area_m2), 1)     AS kwh_per_m2,
       round(avg(e.q_avg), 1)                      AS q_avg_kw
FROM district d
JOIN heat_substation s USING (district_id)
JOIN area   a USING (substation_id)
JOIN energy e USING (substation_id)
GROUP BY d.name
HAVING avg(e.q_avg) > 200
ORDER BY q_avg_kw DESC;
