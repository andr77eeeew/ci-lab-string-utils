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
 ('H03','heat','pump_failure',      0.85, 5,'Витрати немає щонайменше 3 год, а зворотка остигає — зупинився насос',  'Диспетчер ІТП; аварійний поріг 3 год (ПР7)'),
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
 ('H03','g_zero_hours','>=',3), ('H03','t_ret_std','>=',1),
 ('H04','q_load','<',0.3), ('H04','g_zero_hours','<',1),
 ('H05','t_sup_avg','<',50), ('H05','dt_avg','>=',10),
 ('H06','t_ret_max','>=',60), ('H06','g_zero_hours','<',1),
 ('H07','pump_failure','is',NULL), ('H07','data_ok','is',NULL),
 ('H08','supply_temp_low','is',NULL), ('H08','data_ok','is',NULL),
 ('H09','low_demand','is',NULL), ('H09','data_ok','is',NULL),
 ('H10','return_overheat','is',NULL), ('H10','data_ok','is',NULL),
 ('H11','t_ret_std','<',0.1), ('H11','data_ok','is',NULL),
 ('H12','data_gap','is',NULL);


-- 4. Еталонні випадки
INSERT INTO kb.test_case VALUES
 ('H-T1','heat','Норма'),
 ('H-T2','heat','Відмова насоса'),
 ('H-T3','heat','Тепла погода'),
 ('H-T4','heat','Недогрів з боку тепломережі'),
 ('H-T5','heat','Перегрів зворотки'),
 ('H-T6','heat','Датчик зворотки завис'),
 ('H-T7','heat','Витратомір показує нуль, температури застигли'),
 ('H-T8','heat','Обрив зв''язку');
INSERT INTO kb.test_fact (case_id, attr, value)
SELECT c, a, v FROM (VALUES
 ('H-T1','q_load',0.72),('H-T1','t_sup_avg',68),('H-T1','dt_avg',20),('H-T1','g_zero_hours',0),('H-T1','t_ret_max',50),('H-T1','t_ret_std',1.4),('H-T1','completeness',1),
 ('H-T2','q_load',0.48),('H-T2','t_sup_avg',68),('H-T2','dt_avg',27),('H-T2','g_zero_hours',8),('H-T2','t_ret_max',50),('H-T2','t_ret_std',10),('H-T2','completeness',1),
 ('H-T3','q_load',0.18),('H-T3','t_sup_avg',45),('H-T3','dt_avg',5),('H-T3','g_zero_hours',0),('H-T3','t_ret_max',41.5),('H-T3','t_ret_std',1.1),('H-T3','completeness',1),
 ('H-T4','q_load',0.47),('H-T4','t_sup_avg',46),('H-T4','dt_avg',13),('H-T4','g_zero_hours',0),('H-T4','t_ret_max',34.5),('H-T4','t_ret_std',1.1),('H-T4','completeness',1),
 ('H-T5','q_load',0.50),('H-T5','t_sup_avg',75),('H-T5','dt_avg',14),('H-T5','g_zero_hours',0),('H-T5','t_ret_max',63),('H-T5','t_ret_std',1.4),('H-T5','completeness',1),
 ('H-T6','q_load',0.83),('H-T6','t_sup_avg',68),('H-T6','dt_avg',23),('H-T6','g_zero_hours',0),('H-T6','t_ret_max',45),('H-T6','t_ret_std',0),('H-T6','completeness',1),
 ('H-T7','q_load',0),   ('H-T7','t_sup_avg',68),('H-T7','dt_avg',23),('H-T7','g_zero_hours',24),('H-T7','t_ret_max',45),('H-T7','t_ret_std',0),('H-T7','completeness',1),
 ('H-T8','q_load',0.72),('H-T8','t_sup_avg',68),('H-T8','dt_avg',20),('H-T8','g_zero_hours',0),('H-T8','t_ret_max',50),('H-T8','t_ret_std',1.4),('H-T8','completeness',0.33)) t(c,a,v);
INSERT INTO kb.test_expect (case_id, conclusion, expected, min_cf) VALUES
 ('H-T1','repair_crew',false,0), ('H-T1','network_claim',false,0), ('H-T1','reduce_supply',false,0), ('H-T1','maintenance_ticket',false,0),
 ('H-T2','repair_crew',true,0.7), ('H-T2','reduce_supply',false,0),
 ('H-T3','reduce_supply',true,0.4), ('H-T3','repair_crew',false,0), ('H-T3','network_claim',false,0),
 ('H-T4','network_claim',true,0.5), ('H-T4','reduce_supply',false,0),
 ('H-T5','reduce_supply',true,0.4), ('H-T5','network_claim',false,0),
 ('H-T6','maintenance_ticket',true,0.7), ('H-T6','repair_crew',false,0),
 ('H-T7','maintenance_ticket',true,0.7), ('H-T7','repair_crew',false,0),
 ('H-T8','maintenance_ticket',true,0.5), ('H-T8','repair_crew',false,0);
