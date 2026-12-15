-- V5: теплові пункти (ІТП), будинки і подинні вимірі (варіант 2)

-- ІТП: зв'язок з наявною таблицею district (район 1 - 0..* ІТП)
CREATE TABLE heat_substation (
  substation_id   integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  code            varchar(20)  NOT NULL UNIQUE,
  address         varchar(200) NOT NULL,
  district_id     integer      NOT NULL REFERENCES district ON DELETE RESTRICT,
  nominal_kw      numeric(7,1) NOT NULL CHECK (nominal_kw > 0),
  commissioned_on date,
  is_automated    boolean      NOT NULL DEFAULT false
);

-- Будинок підключенно рівно до одного ІТП (ІТП 1 - 1..* будинків)
CREATE TABLE building (
  building_id    integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  substation_id  integer      NOT NULL REFERENCES heat_substation ON DELETE RESTRICT,
  address        varchar(200) NOT NULL UNIQUE,
  building_type  varchar(20)  NOT NULL
                 CHECK (building_type IN ('residential', 'school', 'hospital', 'office')),
  heated_area_m2 numeric(9,1) NOT NULL CHECK (heated_area_m2 > 0),
  floors         smallint     CHECK (floors BETWEEN 1 AND 30),
  built_year     smallint     CHECK (built_year BETWEEN 1900 AND 2026)
);

-- Погодинні виміри ІТП (композиція: без ІТП виміри не існують)
CREATE TABLE heat_reading (
  substation_id integer      NOT NULL REFERENCES heat_substation ON DELETE CASCADE,
  measured_at   timestamptz  NOT NULL,
  t_sup         numeric(4,1) NOT NULL CHECK (t_sup BETWEEN 0 AND 150),
  t_ret         numeric(4,1) NOT NULL CHECK (t_ret BETWEEN 0 AND 150),
  g             numeric(6,2) NOT NULL CHECK (g >= 0),
  -- Теплова потужність, кВт: Q = 1,163 * G * (t_под - t_зв); обчислює СКБД
  q             numeric(8,2) GENERATED ALWAYS AS (1.163 * g * (t_sup - t_ret)) STORED,
  PRIMARY KEY (substation_id, measured_at),
  CHECK (t_ret <= t_sup)
);
