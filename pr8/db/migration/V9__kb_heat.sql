-- V9: база знань варіанта 2 «Теплові пункти (ІТП)» — домен heat.
-- Факти беруться з таблиць ПР7: airq.heat_substation (code, nominal_kw) і airq.heat_reading (t_sup, t_ret, g, q).

-- 1. Факти: добові ознаки кожного ІТП
CREATE VIEW kb.v_facts_heat AS
WITH h AS (                                   -- погодинні виміри з кодом ІТП і добою за київським часом
  SELECT s.code AS obj, r.measured_at,
         (r.measured_at AT TIME ZONE 'Europe/Kyiv')::date AS day,
         r.t_sup, r.t_ret, r.g, r.q
  FROM airq.heat_reading r
  JOIN airq.heat_substation s USING (substation_id)
),
cal AS (                                      -- календар: усі доби × усі ІТП
  SELECT s.code AS obj, s.nominal_kw, d::date AS day
  FROM airq.heat_substation s,
       generate_series((SELECT min(day) FROM h), (SELECT max(day) FROM h), interval '1 day') AS d
),
daily AS (
  SELECT c.obj, c.day,
         avg(h.q) / c.nominal_kw              AS q_load,        -- частка номінальної потужності
         avg(h.t_sup)                         AS t_sup_avg,     -- середня температура подачі
         avg(h.t_sup - h.t_ret)               AS dt_avg,        -- середній перепад подача − зворотка
         count(*) FILTER (WHERE h.g < 0.5)    AS g_zero_hours,  -- годин без циркуляції
         max(h.t_ret)                         AS t_ret_max,     -- максимум зворотки
         stddev_samp(h.t_ret)                 AS t_ret_std,     -- мінливість зворотки за добу
         count(h.measured_at) / 24.0          AS completeness   -- повнота даних (формула 1)
  FROM cal c
  LEFT JOIN h ON h.obj = c.obj AND h.day = c.day
  GROUP BY c.obj, c.day, c.nominal_kw
)
SELECT d.day, d.obj, v.attr, round(v.value::numeric, 3) AS value
FROM daily d
CROSS JOIN LATERAL (VALUES
  ('q_load',       d.q_load),
  ('t_sup_avg',    d.t_sup_avg),
  ('dt_avg',       d.dt_avg),
  ('g_zero_hours', d.g_zero_hours::numeric),
  ('t_ret_max',    d.t_ret_max),
  ('t_ret_std',    d.t_ret_std),
  ('completeness', d.completeness)) AS v(attr, value);

INSERT INTO kb.domain VALUES ('heat', 'Діагностика індивідуальних теплових пунктів (варіант 2)', 'kb.v_facts_heat');


-- 2. Словник понять
INSERT INTO kb.attribute (domain, attr, kind, unit, description) VALUES
 ('heat','q_load',            'measured','частка','Середня теплова потужність за добу / номінальна потужність ІТП'),
 ('heat','t_sup_avg',         'measured','°C',    'Середня температура подачі за добу'),
 ('heat','dt_avg',            'measured','°C',    'Середній перепад температур подачі і зворотки'),
 ('heat','g_zero_hours',      'measured','год',   'Кількість годин доби з витратою < 0,5 м³/год'),
 ('heat','t_ret_max',         'measured','°C',    'Максимальна температура зворотки за добу'),
 ('heat','t_ret_std',         'measured','°C',    'Стандартне відхилення температури зворотки за добу'),
 ('heat','completeness',      'measured','частка','Частка годин доби з вимірами'),
 ('heat','data_ok',           'derived', NULL,    'Дані доби повні'),
 ('heat','data_gap',          'derived', NULL,    'Пропуск даних (обрив зв''язку з контролером)'),
 ('heat','pump_failure',      'derived', NULL,    'Відмова циркуляційного насоса'),
 ('heat','low_demand',        'derived', NULL,    'Низьке теплоспоживання (тепла погода)'),
 ('heat','supply_temp_low',   'derived', NULL,    'Недогрів: тепломережа подає занадто холодний теплоносій'),
 ('heat','return_overheat',   'derived', NULL,    'Перегрів зворотки: будинки не відбирають тепло (недовідбір)'),
 ('heat','repair_crew',       'action',  NULL,    'Викликати аварійну бригаду на ІТП'),
 ('heat','network_claim',     'action',  NULL,    'Надіслати претензію теплопостачальнику'),
 ('heat','reduce_supply',     'action',  NULL,    'Знизити подачу тепла на ІТП (налагодити регулятор)'),
 ('heat','maintenance_ticket','action',  NULL,    'Заявка на перевірку зв''язку і датчиків ІТП');

-- 3. Правила
INSERT INTO kb.rule (rule_id, domain, conclusion, cf, priority, explanation, source) VALUES
 ('H01','heat','data_ok',           1.00,10,'Є щонайменше 75 % погодинних вимірів',                                   'Регламент диспетчерської'),
 ('H02','heat','data_gap',          1.00,10,'Менше 75 % погодинних вимірів',                                          'Регламент диспетчерської'),
 ('H03','heat','pump_failure',      0.85, 5,'Витрати немає щонайменше 3 год — зупинився насос',                       'Диспетчер ІТП; аварійний поріг 3 год (ПР7)'),
 ('H04','heat','low_demand',        0.70, 5,'Потужність нижче 30 % номіналу за нормальної циркуляції — тепла погода','Інженер ІТП; поріг 30 % номіналу (ПР7)'),
 ('H05','heat','supply_temp_low',   0.80, 5,'Подача холодніша за 50 °C, хоча будинки відбирають тепло',             'Договір теплопостачання: мінімальна температура подачі'),
 ('H06','heat','return_overheat',   0.70, 5,'Зворотка гарячіша за 60 °C за нормальної циркуляції — тепло не відбирається','Температурний графік ІТП: зворотка ≤ 55 °C + 5 °C запасу'),
 ('H07','heat','repair_crew',       0.90, 1,'Відмова насоса за повних даних — аварійна бригада',                    'Регламент диспетчерської'),
 ('H08','heat','network_claim',     0.70, 1,'Недогрів за повних даних — претензія тепломережі',                     'Договір теплопостачання'),
 ('H09','heat','reduce_supply',     0.60, 1,'Низьке споживання за повних даних — знизити подачу і заощадити',       'Енергоменеджер'),
 ('H10','heat','reduce_supply',     0.60, 1,'Недовідбір тепла за повних даних — знизити подачу, налагодити регулятор','Енергоменеджер'),
 ('H11','heat','maintenance_ticket',0.80, 1,'Зворотка не змінюється протягом доби — датчик завис',                  'Паспорт датчика: роздільна здатність 0,1 °C'),
 ('H12','heat','maintenance_ticket',0.60, 1,'Пропуск даних — перевірити зв''язок і контролер',                      'Регламент диспетчерської');
INSERT INTO kb.rule_condition (rule_id, attr, op, value) VALUES
 ('H01','completeness','>=',0.75),
 ('H02','completeness','<',0.75),
 ('H03','g_zero_hours','>=',3),
 ('H04','q_load','<',0.3), ('H04','g_zero_hours','<',1),
 ('H05','t_sup_avg','<',50), ('H05','dt_avg','>=',10),
 ('H06','t_ret_max','>=',60), ('H06','g_zero_hours','<',1),
 ('H07','pump_failure','is',NULL), ('H07','data_ok','is',NULL),
 ('H08','supply_temp_low','is',NULL), ('H08','data_ok','is',NULL),
 ('H09','low_demand','is',NULL), ('H09','data_ok','is',NULL),
 ('H10','return_overheat','is',NULL), ('H10','data_ok','is',NULL),
 ('H11','t_ret_std','<',0.1), ('H11','data_ok','is',NULL),
 ('H12','data_gap','is',NULL);
