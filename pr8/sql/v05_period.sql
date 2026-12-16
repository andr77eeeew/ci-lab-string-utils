SET client_encoding = 'UTF8';
SET search_path = airq, public;
-- v05. База знань на всіх даних варіанта: листопад 2025 р. (дані ПР7) + сценарні доби 01–03.12.2025
SELECT * FROM kb.infer('heat', date '2025-11-01', date '2025-12-03');

-- (а) Скільки діб кожен висновок і кожна дія діяли для кожного ІТП (data_ok не показуємо — вона щодоби)
SELECT f.obj, f.attr, a.kind, count(*) AS days, round(avg(f.cf), 3) AS avg_cf,
       string_agg(to_char(f.day, 'DD.MM'), ', ' ORDER BY f.day) AS dates
FROM kb.fact f
JOIN kb.attribute a ON a.domain = f.domain AND a.attr = f.attr
WHERE f.domain = 'heat' AND f.derived AND a.kind IN ('derived', 'action') AND f.attr <> 'data_ok'
GROUP BY f.obj, f.attr, a.kind
ORDER BY f.obj, a.kind DESC, f.attr;

-- (б) Творче питання: яка умова відрізняє аварію насоса від теплої погоди на даних ПР7 (листопад, 240 ІТП-діб)
WITH f AS (
  SELECT day, obj,
         max(value) FILTER (WHERE attr = 'q_load')       AS q_load,
         max(value) FILTER (WHERE attr = 'g_zero_hours') AS g0,
         max(value) FILTER (WHERE attr = 't_ret_std')    AS t_ret_std
  FROM kb.v_facts_heat
  WHERE day BETWEEN date '2025-11-01' AND date '2025-11-30'
  GROUP BY day, obj
)
SELECT c.n, c.criterion,
       count(f.day) AS days,
       string_agg(f.obj || ' ' || to_char(f.day, 'DD.MM'), ', ' ORDER BY f.day, f.obj) AS where_fired
FROM (VALUES (1, 'q_load < 0,3 («потужність упала»)'),
             (2, 'g_zero_hours >= 3 (H03, перша версія)'),
             (3, 'g_zero_hours >= 3 І t_ret_std >= 1 (H03)')) AS c(n, criterion)
LEFT JOIN f ON (c.n = 1 AND f.q_load < 0.3)
            OR (c.n = 2 AND f.g0 >= 3)
            OR (c.n = 3 AND f.g0 >= 3 AND f.t_ret_std >= 1)
GROUP BY c.n, c.criterion
ORDER BY c.n;
