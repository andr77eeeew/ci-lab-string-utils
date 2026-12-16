SET client_encoding = 'UTF8';
SET search_path = airq, public;
-- v01. Факти домену heat за сценарні доби 01–03.12.2025 (одна строка — ІТП за добу)
SELECT day, obj,
       max(value) FILTER (WHERE attr = 'q_load')       AS q_load,
       max(value) FILTER (WHERE attr = 't_sup_avg')    AS t_sup,
       max(value) FILTER (WHERE attr = 'dt_avg')       AS dt,
       max(value) FILTER (WHERE attr = 'g_zero_hours') AS g0,
       max(value) FILTER (WHERE attr = 't_ret_max')    AS t_ret_max,
       max(value) FILTER (WHERE attr = 't_ret_std')    AS t_ret_std,
       max(value) FILTER (WHERE attr = 'completeness') AS compl
FROM kb.v_facts_heat
WHERE day BETWEEN date '2025-12-01' AND date '2025-12-03'
GROUP BY day, obj
ORDER BY day, obj;
