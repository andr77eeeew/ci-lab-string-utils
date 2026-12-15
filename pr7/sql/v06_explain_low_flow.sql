-- v06. План виконання запиту диспетчера «години з майже нульовою витратою» (G < 0,5 м³/год)
-- за листопад. Умова за значенням g, а не за ключем: індекс PK (substation_id, measured_at)
-- тут не допомагає. Виконайте ДО і ПІСЛЯ міграції V6 і порівняйте план та час.
SET client_encoding = 'UTF8';
SET search_path TO airq, public;
EXPLAIN (ANALYZE, BUFFERS)
SELECT substation_id, measured_at, g, q
FROM heat_reading
WHERE g < 0.5
  AND measured_at >= '2025-11-01 00:00+02' AND measured_at < '2025-12-01 00:00+02'
ORDER BY measured_at;
