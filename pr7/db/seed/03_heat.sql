-- Дані варіанта 2: 8 ІТП (по 2 у кожному районі), 20 будинків,
-- погодинні виміри за листопад 2025 р. (8 ІТП × 720 год = 5760 рядків).
-- Події: аварія насоса на ITP-04 12.11 08:00-14:00 (G ≈ 0) і теплий день 18.11 (+15 °C).
-- setseed робить дані однаковими на всіх комп'ютерах і в CI.
SET client_encoding = 'UTF8';
SET search_path TO airq, public;
SELECT setseed(0.7);

-- ІТП: район знаходимо за назвою, а не за district_id
INSERT INTO heat_substation (code, address, district_id, nominal_kw, commissioned_on, is_automated)
SELECT v.code, v.address, d.district_id, v.nominal_kw, v.commissioned_on::date, v.is_automated
FROM (VALUES
  ('ITP-01', 'вул. Сумська, 81',             'Шевченківський',  450, '2012-10-01', true),
  ('ITP-02', 'просп. Науки, 40',             'Шевченківський',  600, '2008-09-15', false),
  ('ITP-03', 'просп. Героїв Харкова, 152',   'Київський',       520, '2015-10-10', true),
  ('ITP-04', 'вул. Академіка Павлова, 140',  'Київський',       380, '2005-11-01', false),
  ('ITP-05', 'вул. Полтавський Шлях, 148',   'Холодногірський', 300, '2003-10-20', false),
  ('ITP-06', 'вул. Холодногірська, 9',       'Холодногірський', 250, '2018-09-30', true),
  ('ITP-07', 'просп. Індустріальний, 22',    'Індустріальний',  480, '2010-10-05', false),
  ('ITP-08', 'вул. Ньютона, 112',            'Індустріальний',  420, '2020-10-01', true)
) AS v(code, address, district, nominal_kw, commissioned_on, is_automated)
JOIN district d ON d.name = v.district;

-- Будинки: ІТП знаходимо за кодом; у кожного ІТП щонайменше один будинок
INSERT INTO building (substation_id, address, building_type, heated_area_m2, floors, built_year)
SELECT s.substation_id, v.address, v.building_type, v.area, v.floors, v.built_year
FROM (VALUES
  ('ITP-01', 'вул. Сумська, 81',               'residential', 4100,  9, 1965),
  ('ITP-01', 'вул. Сумська, 83',               'residential', 2600,  5, 1958),
  ('ITP-01', 'вул. Сумська, 79',               'office',      1500,  4, 1972),
  ('ITP-02', 'просп. Науки, 40',               'residential', 6900, 16, 1984),
  ('ITP-02', 'просп. Науки, 42',               'residential', 3800,  9, 1979),
  ('ITP-03', 'просп. Героїв Харкова, 152',     'residential', 3900,  9, 1981),
  ('ITP-03', 'просп. Героїв Харкова, 154',     'residential', 3900,  9, 1981),
  ('ITP-03', 'просп. Героїв Харкова, 156а',    'school',      2100,  3, 1983),
  ('ITP-04', 'вул. Академіка Павлова, 140',    'residential', 4600, 12, 1987),
  ('ITP-04', 'вул. Академіка Павлова, 142',    'residential', 2400,  5, 1975),
  ('ITP-05', 'вул. Полтавський Шлях, 148',     'residential', 2700,  5, 1961),
  ('ITP-05', 'вул. Полтавський Шлях, 150',     'hospital',    2800,  4, 1970),
  ('ITP-06', 'вул. Холодногірська, 9',         'residential', 3600,  9, 2017),
  ('ITP-06', 'вул. Холодногірська, 11',        'office',       900,  3, 2018),
  ('ITP-07', 'просп. Індустріальний, 22',      'residential', 4200,  9, 1974),
  ('ITP-07', 'просп. Індустріальний, 24',      'residential', 4200,  9, 1974),
  ('ITP-07', 'просп. Індустріальний, 26',      'school',      1800,  3, 1976),
  ('ITP-08', 'вул. Ньютона, 112',              'residential', 5200, 10, 2019),
  ('ITP-08', 'вул. Ньютона, 114',              'residential', 2400, 10, 2020),
  ('ITP-08', 'вул. Ньютона, 116',              'school',      1600,  3, 2021)
) AS v(itp, address, building_type, area, floors, built_year)
JOIN heat_substation s ON s.code = v.itp;

-- Виміри. Модель:
--   t_out   - температура повітря: від +3 °C на початку місяця до -3 °C наприкінці,
--             добовий хід ±3 °C (максимум о 15:00), шум; 18.11 - теплий день (+15 °C);
--   frac    - частка розрахункового навантаження (20 - t_out) / 40;
--   f       - потрібна частка номіналу: ІТП з регулятором стежить за погодою
--             і вночі (23:00-05:00) знижує подачу на 20 %; ІТП без регулятора
--             реагує на погоду слабко і постійно «перетоплює»;
--   g       - витрата майже стала (якісне регулювання), під час аварії насоса 0,1-0,3 м³/год;
--   t_sup   - t_ret + Q / (1,163 · G), щоб потужність відповідала плану.
INSERT INTO heat_reading (substation_id, measured_at, t_sup, t_ret, g)
WITH weather AS MATERIALIZED (
  SELECT t,
         t AT TIME ZONE 'Europe/Kyiv' AS lt,
         CASE WHEN (t AT TIME ZONE 'Europe/Kyiv')::date = date '2025-11-18' THEN 15.0
              ELSE 3.0 - 6.0 * (extract(day FROM t AT TIME ZONE 'Europe/Kyiv') - 1) / 29.0
         END
         + 3.0 * cos(2 * pi() * (extract(hour FROM t AT TIME ZONE 'Europe/Kyiv') - 15) / 24.0)
         + (random() - 0.5) * 2.0 AS t_out
  FROM generate_series('2025-11-01 00:00+02'::timestamptz,
                       '2025-11-30 23:00+02', interval '1 hour') AS t
),
base AS (
  SELECT s.substation_id, w.t, w.lt,
         s.nominal_kw::float8 AS nom,
         CASE WHEN s.is_automated
              THEN (0.1 + 0.9 * greatest(0.05, (20 - w.t_out) / 40.0))
                   * CASE WHEN extract(hour FROM w.lt) >= 23
                            OR extract(hour FROM w.lt) < 5 THEN 0.8 ELSE 1 END
              ELSE 0.35 + 0.45 * greatest(0.05, (20 - w.t_out) / 40.0)
         END AS f,
         (s.code = 'ITP-04' AND w.lt >= '2025-11-12 08:00' AND w.lt < '2025-11-12 14:00') AS pump_off
  FROM heat_substation s
  CROSS JOIN weather w
),
calc AS (
  SELECT substation_id, t, pump_off,
         35 + 25 * f + (random() - 0.5)                    AS t_ret,
         18 + random() * 4                                 AS t_ret_off,
         CASE WHEN pump_off THEN 0.1 + random() * 0.2
              ELSE nom / (1.163 * 25) * (0.9 + 0.1 * random()) END AS g,
         nom * f * (1 + 0.08 * cos(2 * pi() * (extract(hour FROM lt) - 7) / 24.0))
             * (0.97 + 0.06 * random())                    AS q_plan
  FROM base
)
SELECT substation_id, t,
       round((CASE WHEN pump_off THEN t_ret_off + 25
                   ELSE t_ret + q_plan / (1.163 * g) END)::numeric, 1) AS t_sup,
       round((CASE WHEN pump_off THEN t_ret_off ELSE t_ret END)::numeric, 1) AS t_ret,
       round(g::numeric, 2) AS g
FROM calc;

ANALYZE heat_substation;
ANALYZE building;
ANALYZE heat_reading;
