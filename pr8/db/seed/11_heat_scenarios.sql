-- Сценарні доби варіанта 2: 01–03.12.2025 одразу після даних ПР7 (листопад 2025 р.).
-- Значення задано детермінованими формулами (без random) — результат однаковий у всіх і в CI.
-- Спершу видаляється той самий період, тому повторний запуск безпечний.
--   01.12 — усі ІТП у нормі;
--   02.12 — ITP-03: зупинка насоса 06:00–13:59; ITP-06: тепла погода (мала потужність);
--   03.12 — ITP-05: недогрів від тепломережі; ITP-07: перегрів зворотки;
--           ITP-08: датчик зворотки завис на 45,0 °C; ITP-02: обрив зв'язку з 08:00.
SET client_encoding = 'UTF8';
SET search_path = airq, public;

DELETE FROM heat_reading
WHERE measured_at >= timestamptz '2025-12-01 00:00+02'
  AND measured_at <  timestamptz '2025-12-04 00:00+02';

INSERT INTO heat_reading (substation_id, measured_at, t_sup, t_ret, g)
SELECT s.substation_id, t.ts,
       -- подача
       round((CASE
         WHEN s.code = 'ITP-06' AND t.d = date '2025-12-02' THEN 45     -- тепла погода: графік знижено
         WHEN s.code = 'ITP-05' AND t.d = date '2025-12-03' THEN 46     -- недогрів від тепломережі
         WHEN s.code = 'ITP-07' AND t.d = date '2025-12-03' THEN 75     -- перегрів зворотки
         ELSE 68 END + 3 * cos(2 * pi() * (t.hr - 6) / 24))::numeric, 1),
       -- зворотка
       round((CASE
         WHEN s.code = 'ITP-08' AND t.d = date '2025-12-03' THEN 45     -- датчик завис: значення не змінюється
         WHEN s.code = 'ITP-03' AND t.d = date '2025-12-02' AND t.hr BETWEEN 6 AND 13
              THEN 25 - (t.hr - 6)                                       -- насос стоїть: зворотка остигає
         WHEN s.code = 'ITP-06' AND t.d = date '2025-12-02' THEN 40 + 1.5 * cos(2 * pi() * (t.hr - 8) / 24)
         WHEN s.code = 'ITP-05' AND t.d = date '2025-12-03' THEN 33 + 1.5 * cos(2 * pi() * (t.hr - 8) / 24)
         WHEN s.code = 'ITP-07' AND t.d = date '2025-12-03' THEN 61 + 2 * cos(2 * pi() * (t.hr - 8) / 24)
         ELSE 48 + 2 * cos(2 * pi() * (t.hr - 8) / 24) END)::numeric, 1),
       -- витрата: розрахункова (Q_ном при перепаді 25 °C) × 0,9; під час аварії насоса 0,2 м³/год
       round((CASE
         WHEN s.code = 'ITP-03' AND t.d = date '2025-12-02' AND t.hr BETWEEN 6 AND 13 THEN 0.2
         ELSE s.nominal_kw / (1.163 * 25) * 0.9 END)::numeric, 2)
FROM heat_substation s
CROSS JOIN generate_series(timestamptz '2025-12-01 00:00+02',
                           timestamptz '2025-12-03 23:00+02', interval '1 hour') AS g(ts)
CROSS JOIN LATERAL (SELECT g.ts,
                           (g.ts AT TIME ZONE 'Europe/Kyiv')::date AS d,
                           extract(hour FROM g.ts AT TIME ZONE 'Europe/Kyiv')::int AS hr) AS t
WHERE NOT (s.code = 'ITP-02' AND t.d = date '2025-12-03' AND t.hr >= 8);   -- обрив зв'язку: лише 8 год даних

ANALYZE heat_reading;
