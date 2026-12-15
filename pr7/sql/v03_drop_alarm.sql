-- v03. Віконна функція: різке падіння потужності відносно ковзного середнього
-- за попередні 24 год того самого ІТП (сповіщення диспетчеру).
-- Рамка ROWS BETWEEN 24 PRECEDING AND 1 PRECEDING - 24 попередні години без поточної.
SET client_encoding = 'UTF8';
SET search_path TO airq, public;
SELECT code,
       measured_at AT TIME ZONE 'Europe/Kyiv' AS local_time,
       g, q,
       round(q_24h, 1)                         AS q_24h,
       round(100 * (1 - q / q_24h), 0)         AS drop_pct
FROM (
  SELECT s.code, r.measured_at, r.g, r.q,
         avg(r.q) OVER (PARTITION BY r.substation_id
                        ORDER BY r.measured_at
                        ROWS BETWEEN 24 PRECEDING AND 1 PRECEDING) AS q_24h
  FROM heat_reading r
  JOIN heat_substation s USING (substation_id)
) AS w
WHERE q < 0.3 * q_24h          -- потужність упала більш ніж на 70 %
ORDER BY measured_at, code;
