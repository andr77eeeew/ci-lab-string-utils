SET client_encoding = 'UTF8';
SET search_path = airq, public;
-- v04. Еталонні випадки домену heat і перевірка цілісності бази правил
SELECT * FROM kb.run_tests('heat');

SELECT count(*) AS checks, count(*) FILTER (WHERE passed) AS passed
FROM kb.run_tests('heat');

SELECT * FROM kb.check_rules('heat');
