SET client_encoding = 'UTF8';
SET search_path = airq, public;
-- v03. Пояснення найважливішого висновку: чому 02.12.2025 на ITP-03 рекомендовано аварійну бригаду.
-- Спершу виведення за сценарні доби (журнал спрацювань потрібен для kb.explain).
SELECT * FROM kb.infer('heat', date '2025-12-01', date '2025-12-03');

SELECT * FROM kb.explain('heat', date '2025-12-02', 'ITP-03', 'repair_crew');
