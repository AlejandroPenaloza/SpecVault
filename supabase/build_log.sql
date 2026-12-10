/*
  SpecVault Database
  build_log.sql
  -------------------------
  Notes to work as a chronological record of SQL code executed 
  during development, including exploratory queries, testing, 
  data insertion, and structural change.

  This file is intended as a scratchpad timeline and development 
  log. 
  Thus, it is not as a migration, not idempotent, and not a 
  deployment artifact.
  It is not expected to be re-run end-to-end.
  -------------------------
  Alejandro Penaloza
  Created: 2026/01/02
  Updated: 2026/12/10
*/
-- DO NOT RUN IN PRODUCTION


create extension if not exists "uuid-ossp";

-- Create base table 'items'
create table items (
  -- Random generated id if not specified 
  id uuid primary key default uuid_generate_v4(),
  name text not null,
  category text not null,
  description text,
  acquired_date date,
  created_at timestamp default now(),
  updated_at timestamp default now()
);

-- Insert first 'items' record 
INSERT INTO items (name, category)
VALUES ('1914 1 Cent', 'coins');

-- Add columns 'subcollection' and 'theme' in 'items'
ALTER TABLE items
ADD COLUMN subcollection text,
ADD COLUMN theme text;

-- Delete column 'category' in 'items' (columns replacement)
ALTER TABLE items
DROP COLUMN category;

-- Set theme for the first record (accessed by id) in 'items'
UPDATE items
  SET subcollection = 'coins',
  theme = 'US Coins'
WHERE id = '3c5972eb-0a2d-4948-903f-9595965c52e5';

-- Add column 'acquisition cost' (exact monetary value) in 'items'
ALTER TABLE items
ADD COLUMN acquisition_cost numeric(10,2);

-- Add column 'acquisition currency' (ISO-4217, default USD) in 'items'
ALTER TABLE items
ADD COLUMN acquisition_currency char(3) DEFAULT 'USD';

-- Enforce non-negative acquisition cost
ALTER TABLE items
ADD CONSTRAINT acquisition_cost_non_negative
CHECK (acquisition_cost IS NULL OR acquisition_cost >= 0);

-- Enforce valid ISO currency format (3 uppercase letters)
ALTER TABLE items
ADD CONSTRAINT acquisition_currency_format
CHECK (acquisition_currency ~ '^[A-Z]{3}$');

-- Create table 'coins'
-- Coin-specific attributes (1-to-1 with items)
CREATE TABLE coins (
  item_id uuid PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,

  denomination numeric(10,2),           -- Face value (e.g. 0.25, 1.00)
  currency text,                        -- Currency 
  year integer CHECK (year >= 0),       -- Mint year (AD only)
  country text,                         -- Issuing country
  mint text,                            -- Mint name (e.g. Philadelphia)
  mint_code text,                       -- Mint mark (e.g. P, D, S)
  composition text,                     -- Metal composition
  edge text,                            -- Reeded, plain, lettered
  finish text,                          -- Proof, business strike, etc.
  weight numeric(10,4),                 -- Grams
  diameter numeric(10,2),               -- Millimeters
  mark text,                            -- Special marks or privy marks
  prog_theme text,                      -- Program/theme (e.g. State Quarters)
  condition text,                       -- Grade or condition
  obtained_from text,                   -- Source (dealer, gift, etc.)
  mintage bigint CHECK (mintage >= 0),  -- Number minted
  notes text                            -- Free-form notes
);

-- Insert first coin in 'coins' (corresponding to first item in 'items') 
INSERT INTO coins (
  item_id,
  denomination,
  year,
  country,
  mint,
  composition,
  edge,
  weight,
  diameter,
  condition,
  notes
)
VALUES (
  '3c5972eb-0a2d-4948-903f-9595965c52e5',
  0.01,
  1914,
  'United States',
  'US Mint (Philadelphia)',
  'Bronze',
  'Smooth',
  3.11,
  19.05,
  'Circulated',
  'Specification from ucoin.net.'
);

-- constraints of positivity for weight and diameter
ALTER TABLE coins
ADD CONSTRAINT coins_weight_positive
CHECK (weight IS NULL OR weight > 0);

ALTER TABLE coins
ADD CONSTRAINT coins_diameter_positive
CHECK (diameter IS NULL OR diameter > 0);
-- note that weight/diameter IS NULL is not necessary and used for readability

-- Create index 'idx_items_subcollection' of column 'subcollection' 
-- in 'items'
CREATE INDEX idx_items_subcollection
ON items(subcollection);

-- change of type from timestamp to timestamptz
ALTER TABLE items
  ALTER COLUMN created_at TYPE timestamptz
  USING created_at AT TIME ZONE 'UTC';

ALTER TABLE items
  ALTER COLUMN updated_at TYPE timestamptz
  USING updated_at AT TIME ZONE 'UTC';

-- decided to move feature 'obtained_from' from 'coins' to base table 'items' 
-- since it is likely a feature for all subcollection (all items).
-- create column 'obtained_from' in 'items'
ALTER TABLE items
ADD COLUMN obtained_from text;

-- migrate existing data in coins.obtained_from to items.obtained_from
UPDATE items i
SET obtained_from = c.obtained_from
FROM coins c
WHERE c.item_id = i.id
  AND c.obtained_from IS NOT NULL
  AND i.obtained_from IS NULL;

-- eliminate column 'obtained_from' in 'coins'
ALTER TABLE coins
DROP COLUMN obtained_from;


-- create table banknotes
-- banknote-specific attributes (1-to-1 with items)
CREATE TABLE banknotes (
  item_id uuid PRIMARY KEY
    REFERENCES items(id)
    ON DELETE CASCADE,

  denomination numeric(10,2),           -- face value
  currency text,                        -- currency name (may be historical)
  country text,                         -- issuing country or region
  issuer text,                          -- central bank or authority
  material text,                        -- paper, polymer, hybrid

  issue_date date,                      -- stored as full date
  issue_date_precision text             -- date precision reach (year, month, or day)
    CHECK (issue_date_precision IN ('year', 'month', 'day')
  ),

  width numeric(10,2)                   -- millimeters
    CHECK (width IS NULL OR width > 0),
  height numeric(10,2)                  -- millimeters
    CHECK (height IS NULL OR height > 0),

  series text,                          -- series/serial number
  condition text,                       -- grade or condition
  notes text                            -- free-form notes
);

-- Enforce logical consistency between issue_date and issue_date_precision
ALTER TABLE banknotes 
ADD CONSTRAINT banknotes_issue_date_consistency
CHECK (
  (issue_date IS NULL AND issue_date_precision IS NULL)
OR
  (issue_date IS NOT NULL AND issue_date_precision IS NOT NULL)
);


-- Insert another demo item record
-- single transaction using common table expression 
-- and returning result (generated id)
BEGIN;

WITH new_item AS (
  INSERT INTO items (
    name, 
    acquired_date, 
    subcollection,
    theme,
    obtained_from
  )
  VALUES (
    '1 Bolivar 10/05/1989', 
    '2024-08-03', 
    'banknotes',
    'Venezuelan banknotes', 
    'Ebay/geraval'
  )
  RETURNING id
)
INSERT INTO banknotes (
  item_id,
  denomination,
  currency, 
  country, 
  issuer, 
  issue_date, 
  issue_date_precision, 
  width, 
  height, 
  series
)
SELECT
  id,
  1.00, 
  'Bolivares',
  'Venezuela', 
  'Banco Central de Venezuela (BCV)', 
  '1989-05-10', 
  'day', 
  115, 
  55, 
  'A51283218'
FROM new_item;

COMMIT;


-- create table trading_cards
CREATE TABLE trading_cards (
  item_id uuid PRIMARY KEY
    REFERENCES items(id) ON DELETE CASCADE,

  topic text NOT NULL,                  -- Sport, discipline, or other topic
  brand text,                           -- Topps, Panini, Upper Deck
  set_name text,                        -- Set or series name
  year integer CHECK (year >= 1800),    -- Card issue year
  card_number text,                     -- Alphanumeric
  condition text,                       -- NM, EX, PSA 9,...
  is_autographed boolean DEFAULT false, -- Whether marker autograph on card
  notes text
);


-- create table players
CREATE TABLE players (
  id uuid PRIMARY KEY
    DEFAULT uuid_generate_v4(),

  first_name text NOT NULL,               -- Player first name
  last_name text NOT NULL,                -- Player last name, useful when searching
  nationality char(2),                    -- ISO-3166-1 alpha-2 (e.g. VE, US)

  birth_year integer 
    CHECK (
      birth_year >= 1850                  -- Enforcing time (year) range
      -- BUG: substracts days, not years. 
      -- 2026-02-09: See migration 016_fix_players_birth_year_constraint.sql
      AND birth_year <= EXTRACT(YEAR FROM CURRENT_DATE - 15)
    ),
  notes text                              -- Any other information
);

-- create constraint chk_players_nationality_format
ALTER TABLE players
ADD CONSTRAINT chk_players_nationality_format
CHECK (nationality IS NULL OR nationality ~ '^[A-Z]{2}$');


-- create junction table trading_card_players
CREATE TABLE trading_card_players (
  trading_card_id uuid
    REFERENCES trading_cards(item_id) ON DELETE CASCADE,

  player_id uuid
    REFERENCES players(id) ON DELETE CASCADE,

  player_order smallint NOT NULL,       -- Position/order on the card (1–3)
  team_name text,                       -- Team shown for this player on this card
  jersey_number smallint,               -- Jersey number shown on this card

  PRIMARY KEY (trading_card_id, player_id)
);


-- create constraint uq_trading_card_player_order
-- enforce player_order not repeated between multiple players in trading card
ALTER TABLE trading_card_players
ADD CONSTRAINT uq_trading_card_player_order
UNIQUE (trading_card_id, player_order);


-- 2026-02-09: fix CHECK constraint in players.birth_year (CURRENT_DATE - 15 days, not years)
-- drop incorrect constraint
ALTER TABLE players
DROP CONSTRAINT IF EXISTS players_birth_year_check;

-- add fixed constraint (players)
ALTER TABLE players
ADD CONSTRAINT chk_players_birth_year_range
CHECK (
  birth_year >= 1850
  AND birth_year <= (EXTRACT(YEAR FROM CURRENT_DATE)::int - 15)
);


-- 2026-02-09: created constraints for trading_card_players.player_order 
-- and trading_card_players.jersey_number.
-- add constraint chk_player_order_range
ALTER TABLE trading_card_players
ADD CONSTRAINT chk_player_order_range
CHECK (player_order BETWEEN 1 AND 3);

-- add constraint chk_player_jersey_number_range
ALTER TABLE trading_card_players
ADD CONSTRAINT chk_player_jersey_number_range
CHECK (jersey_number IS NULL OR jersey_number BETWEEN 0 AND 99);


-- 2026-02-10: altered columns items.created_at, items.updated_at, 
-- trading_cards.is_autographed to be NOT NULL (no meaningful NULL state)
-- alter created_at, updated_at to be NOT NULL
ALTER TABLE items
ALTER COLUMN created_at SET NOT NULL,
ALTER COLUMN updated_at SET NOT NULL;

-- alter is_autographed to be NOT NULL
ALTER TABLE trading_cards
ALTER COLUMN is_autographed SET NOT NULL;


-- 2026-02-10: drop existing constraint chk_players_birth_year_range and add it 
-- again allowing NULL values for players.birth_year.

-- drop current constraint chk_players_birth_year_range
ALTER TABLE players
DROP CONSTRAINT chk_players_birth_year_range;

-- recreate constraint allowing NULL
ALTER TABLE players
ADD CONSTRAINT chk_players_birth_year_range
CHECK (
  birth_year IS NULL OR (
    birth_year >= 1850
    AND birth_year <= (EXTRACT(YEAR FROM CURRENT_DATE)::int - 15)
  )
);


-- 2026-02-19: add player position columns in players, trading_card_players 
-- and corresponding constraints for format validation

-- add position column to players
ALTER TABLE players
ADD COLUMN primary_position text;

-- add card-specific position to trading_card_players
ALTER TABLE trading_card_players
ADD COLUMN position text;

-- format validation (traditional position abbreviations)
-- for both columns 
ALTER TABLE players
ADD CONSTRAINT chk_players_prim_pos_format 
CHECK (primary_position IS NULL OR primary_position ~ '^[A-Z]{1,2}[A-Z]?$|^[1-3]B$');

ALTER TABLE trading_card_players
ADD CONSTRAINT chk_trading_card_players_position_format
CHECK (position IS NULL OR position ~ '^[A-Z]{1,2}[A-Z]?$|^[1-3]B$');


-- insert single demo trading card row to base table items
-- subsequently, to tables trading_cards, players, and junction 
-- table trading_card_players
BEGIN;

WITH
-- base item and capture id
new_item AS (
  INSERT INTO items (name, acquired_date, subcollection, theme, obtained_from)
  VALUES (
    'Bobby Abreu Baseball Card Fleer 2001',
    '2014-11-15',
    'trading cards',
    'Baseball Cards',
    'Previous collection'
  )
  RETURNING id
),

-- trading_cards row using new item id
new_card AS (
  INSERT INTO trading_cards (
    item_id, topic, brand, set_name, year, card_number, is_autographed
  )
  SELECT
    id,
    'Baseball',
    'Fleer',
    'Fleer 2001',
    2001,
    '76',
    false
  FROM new_item
  RETURNING item_id
),

-- player row
new_player AS (
  INSERT INTO players (first_name, last_name, nationality, birth_year, primary_position)
  VALUES ('Bobby', 'Abreu', 'VE', 1974, 'OF')
  RETURNING id
)

-- 4) Link player to the card (junction row)
INSERT INTO trading_card_players (
  trading_card_id, player_id, player_order, team_name, jersey_number, position
)
SELECT
  (SELECT item_id FROM new_card),
  (SELECT id FROM new_player),
  1,
  'Philadelphia Phillies',
  53,
  'OF';

COMMIT;


-- 2026-02-23: create table stamps to represent subcollection stamps

-- create table stamps
-- stamp-specific attributes (1-to-1 with items)
CREATE TABLE stamps (
  item_id uuid PRIMARY KEY
    REFERENCES items(id)
    ON DELETE CASCADE,

  country text,                           -- Issuing country/region
  issue_year integer                      -- approximate year if exact date unknown
    CHECK (issue_year IS NULL OR 
      (issue_year >= 1600 AND issue_year <= EXTRACT(YEAR FROM CURRENT_DATE)::int)),

  issue_date date,                        -- exact issue date if known (optional)
  denomination_text text,                 -- "5c", "1 euro", 0.5 bolívares, 2£, etc.
  currency text,                          -- Optional: "USD", "EUR", "GBP", etc. (or leave null)

  stamp_type text,                        -- definitive, commemorative, airmail, revenue, etc.
  format text,                            -- single, pair, strip, block, sheet, souvenir sheet
  perforation text,                       -- e.g., "11", "12 1/2", "imperforate"
  watermark text,                         -- if applicable
  printing_method text,                   -- engraved, litho, offset, etc.
  color text,                             -- dominating color in stamp

  condition text,                         -- MNH, MH, Used, CTO, etc.
  is_on_cover boolean DEFAULT false NOT NULL,  -- true if item is a cover (simple flag for now)

  catalog_system text,                    -- Scott, Michel, Stanley Gibbons, Yvert, etc.
  catalog_number text,                    -- e.g., "Scott 1234"
  notes text
);

-- alter table stamps to rename column to main_color
ALTER TABLE stamps
RENAME COLUMN color TO main_color;


-- Insert another demo item record
-- single transaction using common table expression 
-- and returning result (generated id)
BEGIN;

WITH new_item AS (
  INSERT INTO items (
    name, acquired_date, subcollection, theme, obtained_from
  )
  VALUES (
    '3 Cents USA Stamp 1952',
    '2022-05-30',
    'stamps',
    'USA',
    'Mount Rushmore National Memorial gift shop; Keystone, SD'
  )
  RETURNING id
)
INSERT INTO stamps (
  item_id,
  country,
  issue_year,
  issue_date,
  denomination_text,
  currency,
  stamp_type,
  format,
  perforation,
  printing_method,
  main_color,
  condition,
  catalog_system,
  catalog_number,
  notes
)
SELECT
  id,
  'USA',
  1952,
  '1952-08-11',
  '3 cents',
  'USD',
  'commemorative',
  'single',
  '10 1/2 x 11',
  'rotary press',
  'green',
  'Mint',
  'Scott',
  'US1011',
  'Commemorates the 25th anniversary of the Mount Rushmore National Memorial. 
    Obtained there during road trip to South Dakota.'
FROM new_item;

COMMIT;


-- 2026-03-04: create table taxa to be included in representation of 
-- subcollection lepidoptera

-- create table taxa
-- biological taxonomy hierarchy used to classify Lepidoptera specimens
CREATE TABLE taxa (
  id uuid PRIMARY KEY
    DEFAULT uuid_generate_v4(),

  tax_name text NOT NULL,
  rank text NOT NULL,

  parent_id uuid
    REFERENCES taxa(id)
    ON DELETE RESTRICT,

  authority text,     -- e.g. "Linnaeus, 1758"
  common_name text,   -- optional vernacular name
  notes text,

  CONSTRAINT chk_taxa_rank
    CHECK (
      rank IN (
        'family',
        'subfamily',
        'tribe',
        'subtribe',
        'genus',
        'species',
        'subspecies'
      )
    )
);


-- 2026-03-20: update table taxa

-- alter table taxa to add column type_locality
ALTER TABLE taxa
ADD COLUMN type_locality text;

-- add indexes for traversal of taxa
CREATE INDEX idx_taxa_tax_name
ON taxa(tax_name);

CREATE INDEX idx_taxa_parent_id
ON taxa(parent_id);


-- 2026-03-21: add trigger function validate_parent_child_rank to be used in trigger trg_parent_child_rank
-- also to add table specimens and corresponding trigger.

-- validate taxa hierarchy by enforcing allowed parent-child rank combinations.
-- ensures family is root-only and lower ranks attach only to valid parent ranks.
CREATE OR REPLACE FUNCTION validate_parent_child_rank()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  parent_rank text;
BEGIN
  -- family must not have a parent
  IF NEW.rank = 'family' THEN
    IF NEW.parent_id IS NOT NULL THEN
      RAISE EXCEPTION
        'Taxon with rank "family" cannot have a parent';
    END IF;

    RETURN NEW;
  END IF;

  -- all non-family ranks must have a parent
  IF NEW.parent_id IS NULL THEN
    RAISE EXCEPTION
      'Taxon with rank "%" must have a parent', NEW.rank;
  END IF;

  -- prevent self-parenting
  IF NEW.parent_id = NEW.id THEN
    RAISE EXCEPTION
      'Taxon cannot be its own parent';
  END IF;

  -- look up parent rank
  SELECT t.rank
  INTO parent_rank
  FROM taxa t
  WHERE t.id = NEW.parent_id;

  -- validate allowed parent-child combinations
  IF NEW.rank = 'subfamily' AND parent_rank <> 'family' THEN
    RAISE EXCEPTION
      'Invalid parent rank: subfamily must have parent rank family, got %', parent_rank;

  ELSIF NEW.rank = 'tribe' AND parent_rank NOT IN ('family', 'subfamily') THEN
    RAISE EXCEPTION
      'Invalid parent rank: tribe must have parent rank family or subfamily, got %', parent_rank;

  ELSIF NEW.rank = 'subtribe' AND parent_rank NOT IN ('family', 'subfamily', 'tribe') THEN
    RAISE EXCEPTION
      'Invalid parent rank: subtribe must have parent rank family, subfamily, or tribe, got %', parent_rank;

  ELSIF NEW.rank = 'genus' AND parent_rank NOT IN ('family', 'subfamily', 'tribe', 'subtribe') THEN
    RAISE EXCEPTION
      'Invalid parent rank: genus must have parent rank family, subfamily, tribe, or subtribe, got %', parent_rank;

  ELSIF NEW.rank = 'species' AND parent_rank <> 'genus' THEN
    RAISE EXCEPTION
      'Invalid parent rank: species must have parent rank genus, got %', parent_rank;

  ELSIF NEW.rank = 'subspecies' AND parent_rank <> 'species' THEN
    RAISE EXCEPTION
      'Invalid parent rank: subspecies must have parent rank species, got %', parent_rank;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_parent_child_rank ON taxa;

CREATE TRIGGER trg_validate_parent_child_rank
BEFORE INSERT OR UPDATE OF rank, parent_id
ON taxa
FOR EACH ROW
EXECUTE FUNCTION validate_parent_child_rank();


-- create table specimens
-- Under the current project scope, at most one specimen is stored
-- per species or subspecies represented in the collection.
CREATE TABLE specimens (
  item_id uuid PRIMARY KEY
    REFERENCES items(id)
    ON DELETE CASCADE,

  taxon_id uuid NOT NULL
    REFERENCES taxa(id)
    ON DELETE RESTRICT,

  sex text
    CHECK (sex IN (
      'male', 
      'female', 
      'unknown'
    )
  ),

  wingspan_mm numeric(5,2)
    CHECK (wingspan_mm IS NULL OR wingspan_mm > 0),

  main_color text,
  notes text,

  CONSTRAINT uq_specimens_taxon_id
    UNIQUE (taxon_id)
);

-- create function check_spec_taxon_rank()
-- Ensure specimen records reference only species- or subspecies-level taxa.
CREATE OR REPLACE FUNCTION check_spec_taxon_rank()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_rank text;
BEGIN
  SELECT rank
  INTO v_rank
  FROM taxa
  WHERE id = NEW.taxon_id;

  IF v_rank IS NULL THEN
    RAISE EXCEPTION
      'taxon_id % does not exist in taxa',
      NEW.taxon_id;
  END IF;

  IF v_rank NOT IN ('species', 'subspecies') THEN
    RAISE EXCEPTION
      'specimens.taxon_id must reference a taxon of rank species or subspecies (got %)',
      v_rank;
  END IF;

  RETURN NEW;
END;
$$;

-- create trigger trg_spec_check_taxon_rank
-- Validate that each specimen points only to a species- or subspecies-level taxon.
CREATE TRIGGER trg_spec_check_taxon_rank
BEFORE INSERT OR UPDATE OF taxon_id
ON specimens
FOR EACH ROW
EXECUTE FUNCTION check_spec_taxon_rank();


-- 2026-03-27: add table regions and corresponding indexes 
-- idx_regions_parent_node and idx_regions_name

-- create table regions
-- hierarchical geographic regions used of taxon occurrence/distribution
CREATE TABLE regions (
  code text PRIMARY KEY,
  name text NOT NULL,
  region_type text NOT NULL,
  parent_code text
    REFERENCES regions(code)
    ON DELETE RESTRICT,
  notes text,
  CONSTRAINT chk_regions_type
    CHECK (
      region_type IN (
        'continent',
        'country',
        'state',
        'province',
        'department',
        'region',
        'locality',
        'other'
      )
    ),
  CONSTRAINT chk_regions_not_self_parent
    CHECK (parent_code IS NULL OR parent_code <> code)
);

-- index for recursive traversal of the geographic region hierarchy
CREATE INDEX idx_regions_parent_code
ON regions(parent_code);

-- index for lookup of regions by name
CREATE INDEX idx_regions_name
ON regions(name);



-- 2026-03-29: add table taxon_regions and 
-- idx_taxon_regions_region_code and idx_taxon_regions_taxon_id

-- create table taxon_regions
-- many-to-many relation between taxa and geographic regions where they occur
CREATE TABLE taxon_regions (
  taxon_id uuid NOT NULL
    REFERENCES taxa(id)
    ON DELETE CASCADE,
  region_code text NOT NULL
    REFERENCES regions(code)
    ON DELETE RESTRICT,
  occurrence_status text
    CHECK (
      occurrence_status IS NULL OR occurrence_status IN (
        'present',
        'native',
        'endemic',
        'introduced',
        'uncertain'
      )
    ),
  notes text,
  PRIMARY KEY (taxon_id, region_code)
);

-- index for lookup of taxon-region rows by region
CREATE INDEX idx_taxon_regions_region_code
ON taxon_regions(region_code);

-- index for lookup of taxon-region rows by taxon
CREATE INDEX idx_taxon_regions_taxon_id
ON taxon_regions(taxon_id);


-- 2026-04-02: substitute constraint to check on options for the type of 
-- geographical distribution area of specimens' occurrence, by dropping 
-- chk_regions_type and adding chk_area_type
-- Also, to update column regions.region_type to area_type

-- drop old constraint
ALTER TABLE regions
DROP CONSTRAINT chk_regions_type;

-- add new constraint
ALTER TABLE regions
ADD CONSTRAINT chk_area_type
CHECK (
  region_type IN (
    'hemisphere',
    'continent',
    'country',
    'state',
    'province',
    'department',
    'biogeographic_region',
    'ecoregion',
    'habitat_zone',
    'other'
  )
);

-- rename column region_type -> area_type
ALTER TABLE regions
RENAME COLUMN region_type TO area_type;


-- 2026-04-03: rename table regions to distribution_areas, so that it represents 
-- more accurately the geographical ranges of occurrence of specimens
-- Also renaming corresponding indexes and constraint

-- rename table regions to distribution_areas
ALTER TABLE regions
RENAME TO distribution_areas;

-- rename indexes
ALTER INDEX idx_regions_parent_code
RENAME TO idx_dist_areas_parent_code;

ALTER INDEX idx_regions_name
RENAME TO idx_dist_areas_name;

-- rename constraint within table
ALTER TABLE distribution_areas
RENAME CONSTRAINT chk_regions_not_self_parent TO chk_dist_areas_not_self_parent;


-- 2026-04-05: renamed table taxon_regions to taxon_dist_areas, unnamed constraint, so as 
-- column regions_code to area_code and indexes idx_taxon_regions_region_code, 
-- idx_taxon_regions_taxon_id to idx_taxon_dist_areas_area_code, idx_dist_areas_taxon_id respectively

-- rename table
ALTER TABLE taxon_regions
RENAME TO taxon_dist_areas;

-- rename to taxon_dist_areas.area_code
ALTER TABLE taxon_dist_areas
RENAME COLUMN region_code TO area_code;

-- rename taxon_dist_areas indexes
ALTER INDEX idx_taxon_regions_region_code
RENAME TO idx_taxon_dist_areas_area_code;

ALTER INDEX idx_taxon_regions_taxon_id
RENAME TO idx_taxon_dist_areas_taxon_id;

-- search for unnamed constraint within taxon_dist_areas definition. 
-- the following query run in Supabase SQL Editor searches for its name. 
SELECT
  con.conname AS constraint_name,
  rel.relname AS table_name,
  pg_get_constraintdef(con.oid) AS definition
FROM pg_constraint con
JOIN pg_class rel
  ON rel.oid = con.conrelid
JOIN pg_namespace nsp
  ON nsp.oid = rel.relnamespace
-- just in case, use initial table and updated names
WHERE rel.relname IN ('taxon_regions', 'taxon_dist_areas')
  AND con.contype = 'c'
ORDER BY rel.relname, con.conname;
-- found name: taxon_regions_occurrence_status_check

-- rename constraint to chk_taxon_dist_areas_occur_status
ALTER TABLE taxon_dist_areas
RENAME CONSTRAINT taxon_regions_occurrence_status_check 
TO chk_taxon_dist_areas_occur_status;


-- 2026-04-06: rename constraint for distribution_areas.area_type. 
-- Also, to add new column trading_cards.serial_number, representing a limited edition identifier 
-- indicating the specific copy and total production of the card.

-- rename constraint
ALTER TABLE distribution_areas
RENAME CONSTRAINT chk_area_type
TO chk_distribution_areas_area_type;


-- add column serial_number
-- limited edition identifier
ALTER TABLE trading_cards
ADD COLUMN serial_number text;


-- 2026-04-10: add column dimensions to trading_cards, to store cards size.

-- create column dimensions
ALTER TABLE trading_cards
ADD COLUMN dimensions text NOT NULL DEFAULT '2.5" x 3.5"';

-- create constraint to enforce format
ALTER TABLE trading_cards
ADD CONSTRAINT chk_trading_cards_dimensions_format
CHECK (
  -- allows width x height with usage of "" or mm
  dimensions ~ '^[0-9]+(\.[0-9]+)?(\"| mm) x [0-9]+(\.[0-9]+)?(\"| mm)$'
);


-- 2026-04-16: add taxa rank 'superfamily' into table taxa, and make it root (no further parent).
-- Update trigger tgr_validate_parent_child_rank for taxa rank validation.

-- Drop trigger first
DROP TRIGGER IF EXISTS trg_validate_parent_child_rank ON taxa;

-- Drop and recreate rank constraint
ALTER TABLE taxa
DROP CONSTRAINT chk_taxa_rank;

ALTER TABLE taxa
ADD CONSTRAINT chk_taxa_rank
CHECK (
  rank IN (
    'superfamily',
    'family',
    'subfamily',
    'tribe',
    'subtribe',
    'genus',
    'species',
    'subspecies'
  )
);

-- Replace validation function
CREATE OR REPLACE FUNCTION validate_parent_child_rank()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  parent_rank text;
BEGIN
  -- superfamily must not have a parent
  IF NEW.rank = 'superfamily' THEN
    IF NEW.parent_id IS NOT NULL THEN
      RAISE EXCEPTION
        'Taxon with rank "superfamily" cannot have a parent';
    END IF;

    RETURN NEW;
  END IF;

  -- all non-superfamily ranks must have a parent
  IF NEW.parent_id IS NULL THEN
    RAISE EXCEPTION
      'Taxon with rank "%" must have a parent', NEW.rank;
  END IF;

  -- prevent self-parenting
  IF NEW.parent_id = NEW.id THEN
    RAISE EXCEPTION
      'Taxon cannot be its own parent';
  END IF;

  -- look up parent rank
  SELECT t.rank
  INTO parent_rank
  FROM taxa t
  WHERE t.id = NEW.parent_id;

  -- validate allowed parent-child combinations
  IF NEW.rank = 'family' AND parent_rank <> 'superfamily' THEN
    RAISE EXCEPTION
      'Invalid parent rank: family must have parent rank superfamily, got %', parent_rank;

  ELSIF NEW.rank = 'subfamily' AND parent_rank NOT IN ('superfamily', 'family') THEN
    RAISE EXCEPTION
      'Invalid parent rank: subfamily must have parent rank superfamily or family, got %', parent_rank;

  ELSIF NEW.rank = 'tribe' AND parent_rank NOT IN ('family', 'subfamily') THEN
    RAISE EXCEPTION
      'Invalid parent rank: tribe must have parent rank family or subfamily, got %', parent_rank;

  ELSIF NEW.rank = 'subtribe' AND parent_rank NOT IN ('family', 'subfamily', 'tribe') THEN
    RAISE EXCEPTION
      'Invalid parent rank: subtribe must have parent rank family, subfamily, or tribe, got %', parent_rank;

  ELSIF NEW.rank = 'genus' AND parent_rank NOT IN ('family', 'subfamily', 'tribe', 'subtribe') THEN
    RAISE EXCEPTION
      'Invalid parent rank: genus must have parent rank family, subfamily, tribe, or subtribe, got %', parent_rank;

  ELSIF NEW.rank = 'species' AND parent_rank <> 'genus' THEN
    RAISE EXCEPTION
      'Invalid parent rank: species must have parent rank genus, got %', parent_rank;

  ELSIF NEW.rank = 'subspecies' AND parent_rank <> 'species' THEN
    RAISE EXCEPTION
      'Invalid parent rank: subspecies must have parent rank species, got %', parent_rank;
  END IF;

  RETURN NEW;
END;
$$;

-- Recreate trigger
CREATE TRIGGER trg_validate_parent_child_rank
BEFORE INSERT OR UPDATE OF rank, parent_id
ON taxa
FOR EACH ROW
EXECUTE FUNCTION validate_parent_child_rank();


-- 2026-04-17: first insert of data for subcollection Lepidoptera, by using two transactions.
-- The first one adds the distribution area (only one) into distribution_areas and the taxa into taxa

BEGIN;

-- Distribution area insert
INSERT INTO distribution_areas (
  code,
  name,
  area_type,
  parent_code,
  notes
)
VALUES (
  'NEO',
  'Neotropical realm',
  'biogeographic_region',
  NULL,
  'Seed distribution area for Lepidoptera specimen data'
);

-- Superfamily
INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
VALUES
  ('Papilionoidea', 'superfamily', NULL, 'Latreille, 1802', 'Seed taxonomy row');

-- Families
INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Nymphalidae', 'family', id, 'Rafinesque, 1815', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Papilionoidea' AND rank = 'superfamily';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Pieridae', 'family', id, 'Swainson, 1820', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Papilionoidea' AND rank = 'superfamily';

-- Subfamilies
INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Charaxinae', 'subfamily', id, 'Doherty, 1886', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Nymphalidae' AND rank = 'family';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Cyrestinae', 'subfamily', id, 'Guenée, 1865', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Nymphalidae' AND rank = 'family';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Nymphalinae', 'subfamily', id, 'Swainson, 1827', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Nymphalidae' AND rank = 'family';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Morphinae', 'subfamily', id, 'Newman, 1834', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Nymphalidae' AND rank = 'family';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Heliconiinae', 'subfamily', id, 'Swainson, 1822', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Nymphalidae' AND rank = 'family';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Coliadinae', 'subfamily', id, 'Swainson, 1827', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Pieridae' AND rank = 'family';

-- Tribes
INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Anaeini', 'tribe', id, 'Reuter, 1896', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Charaxinae' AND rank = 'subfamily';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Cyrestini', 'tribe', id, 'Guenée, 1865', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Cyrestinae' AND rank = 'subfamily';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Coeini', 'tribe', id, 'Scudder, 1893', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Nymphalinae' AND rank = 'subfamily';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Brassolini', 'tribe', id, 'Boisduval, 1836', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Morphinae' AND rank = 'subfamily';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Heliconiini', 'tribe', id, 'Swainson, 1822', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Heliconiinae' AND rank = 'subfamily';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Coliadini', 'tribe', id, 'Swainson, 1821', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Coliadinae' AND rank = 'subfamily';

-- Genera
INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Consul', 'genus', id, 'Hübner, 1807', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Anaeini' AND rank = 'tribe';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Memphis', 'genus', id, 'Hübner, 1819', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Anaeini' AND rank = 'tribe';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Marpesia', 'genus', id, 'Hübner, 1818', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Cyrestini' AND rank = 'tribe';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Smyrna', 'genus', id, 'Hübner, 1823', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Coeini' AND rank = 'tribe';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Caligo', 'genus', id, 'Hübner, 1819', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Brassolini' AND rank = 'tribe';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Heliconius', 'genus', id, 'Kluk, 1780', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Heliconiini' AND rank = 'tribe';

INSERT INTO taxa (tax_name, rank, parent_id, authority, notes)
SELECT 'Phoebis', 'genus', id, 'Hübner, 1819', 'Seed taxonomy row'
FROM taxa
WHERE tax_name = 'Coliadini' AND rank = 'tribe';

COMMIT;


-- 2026-04-18: inserted single demo specimen ('Consul fabius') for subcollection Lepidoptera.
-- Updated specimen color approach by splitting it into dorsal, ventral colors.

-- inserting in taxa
BEGIN;

WITH new_species AS (
  INSERT INTO taxa (
    tax_name,
    rank,
    parent_id,
    authority,
    type_locality,
    notes
  )
  SELECT
    'fabius',
    'species',
    t.id,
    'Fabricius, 1775',
    'Peru',
    'Obtained as genus Anaea (junior synonym).'
  FROM taxa t
  WHERE t.tax_name = 'Consul'
    AND t.rank = 'genus'
  RETURNING id
),
-- inserting in items
new_item AS (
  INSERT INTO items (
    name,
    description,
    acquired_date,
    subcollection,
    acquisition_cost,
    obtained_from
  )
  VALUES (
    'Consul fabius specimen',
    'Lepidoptera specimen',
    DATE '2025-08-17',
    'lepidoptera',
    6.47,
    'BicBugs'
  )
  RETURNING id
),
-- inserting in specimens
new_specimen AS (
  INSERT INTO specimens (
    item_id,
    taxon_id,
    sex,
    notes
  )
  SELECT
    ni.id,
    ns.id,
    'unknown',
    'Obtained as genus Anaea (junior synonym).'
  FROM new_item ni
  CROSS JOIN new_species ns
  RETURNING taxon_id
)
-- inserting in taxon_dist_areas
INSERT INTO taxon_dist_areas (
  taxon_id,
  area_code,
  occurrence_status
)
SELECT
  taxon_id,
  'NEO',
  'present'
FROM new_specimen;

COMMIT;

-- create columns dorsal_main_color, ventral_main_color
ALTER TABLE specimens
ADD COLUMN dorsal_main_color text,
ADD COLUMN ventral_main_color text;

-- no data yet in column, so main_color is dropped
ALTER TABLE specimens
DROP COLUMN main_color;

-- update new dorsal_main_color, ventral_main_color
UPDATE specimens s
SET
  dorsal_main_color = 'red',
  ventral_main_color = 'brown'
FROM taxa species
JOIN taxa genus
  ON species.parent_id = genus.id
WHERE s.taxon_id = species.id
  AND species.tax_name = 'fabius'
  AND species.rank = 'species'
  AND genus.tax_name = 'Consul'
  AND genus.rank = 'genus';


-- 2026-04-19: inserted single demo specimen ('Memphis clytemnestra') for subcollection Lepidoptera.

BEGIN;

-- inserting in taxa
WITH new_species AS (
  INSERT INTO taxa (
    tax_name,
    rank,
    parent_id,
    authority,
    type_locality,
    notes
  )
  SELECT
    'clytemnestra',
    'species',
    t.id,
    'Cramer, 1777',
    'Peru',
    'Obtained as genus Anaea (junior synonym).'
  FROM taxa t
  WHERE t.tax_name = 'Memphis'
    AND t.rank = 'genus'
  RETURNING id
),
-- inserting in items
new_item AS (
  INSERT INTO items (
    name, 
    description, 
    acquired_date, 
    subcollection,
    acquisition_cost, 
    obtained_from
  )
  VALUES (
    'Memphis clytemnestra specimen',
    'Lepidoptera specimen',
    DATE '2025-08-17',
    'lepidoptera',
    6.47,
    'BicBugs'
  )
  RETURNING id
),
-- inserting in specimens
new_specimen AS (
  INSERT INTO specimens (
    item_id, 
    taxon_id, 
    sex,
    dorsal_main_color, 
    ventral_main_color,
    notes)
  SELECT 
    ni.id, 
    ns.id, 
    'unknown',
    'brown', 
    'brown', 
    'Obtained as genus Anaea (junior synonym).'
  FROM new_item ni
  CROSS JOIN new_species ns
  RETURNING taxon_id
)
-- inserting in taxon_dist_areas
INSERT INTO taxon_dist_areas (
  taxon_id, 
  area_code, 
  occurrence_status
)
SELECT 
  taxon_id, 
  'NEO', 
  'present'
FROM new_specimen;

COMMIT;


-- 2026-10-23: Rename trading card player tables and columns
-- Generalize table and relationship names to support card subjects
-- beyond athletes, including teams and other personalities.
-- Structural renaming only; existing attributes and constraints remain unchanged.

-- rename players to card_subjects
ALTER TABLE players
RENAME TO card_subjects;

-- rename trading_card_players to subject_appearances
ALTER TABLE trading_card_players
RENAME TO subject_appearances;

-- rename player_id to subject_id
ALTER TABLE subject_appearances
RENAME COLUMN player_id TO subject_id;

-- rename player_order to subject_order
ALTER TABLE subject_appearances
RENAME COLUMN player_order TO subject_order;



/*
  2026-10-24: Migration 043 renamed:
      players              -> card_subjects
      trading_card_players -> subject_appearances
      player_id            -> subject_id
      player_order         -> subject_order

      It is investigated the naming of indexes and constraints 
      regarding tables card_subjects and subject_appearances.
*/

-- Query to retrieve all constraints referring card_subjects and subject_appearances
SELECT
    conrelid::regclass AS table_name,
    conname AS constraint_name,
    CASE contype
        WHEN 'p' THEN 'PRIMARY KEY'
        WHEN 'f' THEN 'FOREIGN KEY'
        WHEN 'u' THEN 'UNIQUE'
        WHEN 'c' THEN 'CHECK'
        WHEN 'x' THEN 'EXCLUSION'
        ELSE contype::text
    END AS constraint_type,
    pg_get_constraintdef(oid) AS definition
FROM pg_constraint
WHERE conrelid IN (
    'public.card_subjects'::regclass,
    'public.subject_appearances'::regclass
)
ORDER BY table_name, constraint_type, constraint_name;

-- query to retrieve indexes in card_subjects, subject_appearances
SELECT
    tablename AS table_name,
    indexname AS index_name,
    indexdef AS definition
FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename IN (
      'card_subjects',
      'subject_appearances'
  )
ORDER BY tablename, indexname;

/*
  2026-10-31: 
  PostgreSQL preserved the existing constraints and indexes,
  including their original names.

  Investigation:
  Queried pg_constraint to inspect constraint names, types,
  and definitions, including constraints originally defined
  without explicit names.

  Queried pg_indexes to inspect indexes associated with the
  renamed tables.

  Findings:
    - 11 constraints retained outdated terminology.
    - PostgreSQL assigns names to unnamed constraints.
    - Three indexes support PRIMARY KEY or UNIQUE constraints.
    - Renaming these constraints automatically renames their
      supporting indexes.
    - No standalone indexes require separate renaming.

  Decision:
    Rename all 11 outdated constraints in migration 044.
    Explicitly declare their final names in schema.sql to
    reproduce the intended database structure and naming.
    No changes to constraint definitions or stored data.
*/

-- renaming constraints for consistency
-- for table card_subjects
ALTER TABLE card_subjects
RENAME CONSTRAINT chk_players_birth_year_range
TO chk_card_subjects_birth_year_range;

ALTER TABLE card_subjects
RENAME CONSTRAINT chk_players_nationality_format
TO chk_card_subjects_nationality_format;

ALTER TABLE card_subjects
RENAME CONSTRAINT chk_players_prim_pos_format
TO chk_card_subjects_prim_pos_format;

ALTER TABLE card_subjects
RENAME CONSTRAINT players_pkey
TO card_subjects_pkey;


-- for table subject_appearances
ALTER TABLE subject_appearances
RENAME CONSTRAINT chk_player_jersey_number_range
TO chk_subject_jersey_number_range;

ALTER TABLE subject_appearances
RENAME CONSTRAINT chk_player_order_range
TO chk_subject_order_range;

ALTER TABLE subject_appearances
RENAME CONSTRAINT chk_trading_card_players_position_format
TO chk_subject_appearances_position_format;

ALTER TABLE subject_appearances
RENAME CONSTRAINT trading_card_players_player_id_fkey
TO subject_appearances_subject_id_fkey;

ALTER TABLE subject_appearances
RENAME CONSTRAINT trading_card_players_trading_card_id_fkey
TO subject_appearances_trading_card_id_fkey;

ALTER TABLE subject_appearances
RENAME CONSTRAINT trading_card_players_pkey
TO subject_appearances_pkey;

ALTER TABLE subject_appearances
RENAME CONSTRAINT uq_trading_card_player_order
TO uq_subject_appearance_order;


/*
  Post-migration verification

  Check the constraint inventory of card_subjects and
  subject_appearances against the expected names and types.
  Expected: 11 rows, all with status PASS.
*/

WITH expected (table_name, constraint_name, constraint_type) AS (
  VALUES
    ('card_subjects', 'card_subjects_pkey', 'p'),
    ('card_subjects', 'chk_card_subjects_birth_year_range', 'c'),
    ('card_subjects', 'chk_card_subjects_nationality_format', 'c'),
    ('card_subjects', 'chk_card_subjects_prim_pos_format', 'c'),

    ('subject_appearances', 'subject_appearances_pkey', 'p'),
    ('subject_appearances', 'subject_appearances_subject_id_fkey', 'f'),
    ('subject_appearances', 'subject_appearances_trading_card_id_fkey', 'f'),
    ('subject_appearances', 'uq_subject_appearance_order', 'u'),
    ('subject_appearances', 'chk_subject_order_range', 'c'),
    ('subject_appearances', 'chk_subject_jersey_number_range', 'c'),
    ('subject_appearances', 'chk_subject_appearances_position_format', 'c')
),
actual AS (
  SELECT
    t.relname::text AS table_name,
    c.conname::text AS constraint_name,
    c.contype::text AS constraint_type,
    pg_get_constraintdef(c.oid) AS definition
  FROM pg_constraint c
  JOIN pg_class t ON t.oid = c.conrelid
  JOIN pg_namespace n ON n.oid = t.relnamespace
  WHERE n.nspname = 'public'
    AND t.relname IN ('card_subjects', 'subject_appearances')
)
SELECT
  COALESCE(e.table_name, a.table_name) AS table_name,
  COALESCE(e.constraint_name, a.constraint_name) AS constraint_name,
  CASE
    WHEN e.constraint_name IS NULL THEN 'UNEXPECTED'
    WHEN a.constraint_name IS NULL THEN 'MISSING'
    WHEN e.constraint_type <> a.constraint_type THEN 'TYPE MISMATCH'
    ELSE 'PASS'
  END AS status,
  a.definition
FROM expected e
FULL JOIN actual a
  ON e.table_name = a.table_name
  AND e.constraint_name = a.constraint_name
ORDER BY table_name, constraint_name;

/*
  Index verification

  Confirm the three supporting indexes have their expected
  names and remain associated with the correct constraints.
  Expected: 3 rows, all with status PASS.
*/

WITH expected (table_name, index_name, constraint_type) AS (
  VALUES
    ('card_subjects', 'card_subjects_pkey', 'p'),
    ('subject_appearances', 'subject_appearances_pkey', 'p'),
    ('subject_appearances', 'uq_subject_appearance_order', 'u')
)
SELECT
  e.table_name,
  e.index_name,
  CASE
    WHEN i.indexrelid IS NOT NULL
      AND c.oid IS NOT NULL
      AND c.conname = e.index_name
      AND c.contype::text = e.constraint_type
    THEN 'PASS'
    ELSE 'FAIL'
  END AS status,
  pg_get_indexdef(i.indexrelid) AS definition
FROM expected e
LEFT JOIN pg_class idx
  ON idx.oid = to_regclass(format('public.%I', e.index_name))
LEFT JOIN pg_index i
  ON i.indexrelid = idx.oid
  AND i.indrelid = to_regclass(format('public.%I', e.table_name))
LEFT JOIN pg_constraint c
  ON c.conindid = i.indexrelid
  AND c.conrelid = i.indrelid
ORDER BY e.table_name, e.index_name;



-- 2026-11-01: To add columns acquisition_format and is_autographed to table items.

-- add shared acquisition and autograph attributes to items
ALTER TABLE items
  ADD COLUMN acquisition_format text,
  ADD COLUMN is_autographed boolean NOT NULL DEFAULT false;

-- query to verify the columns set up
SELECT
  column_name,
  data_type,
  is_nullable,
  column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'items'
  AND column_name IN ('acquisition_format', 'is_autographed')
ORDER BY ordinal_position;


-- restructuring the columns in table trading_cards, including redefining 
-- existing columns, adding and dropping others.

-- rename existing column
ALTER TABLE trading_cards
  RENAME COLUMN topic TO sport_or_topic;

-- add new columns
ALTER TABLE trading_cards
  ADD COLUMN title text,
  ADD COLUMN card_date date,
  ADD COLUMN card_date_precision text,
  ADD COLUMN product_line text,
  ADD COLUMN card_family text,
  ADD COLUMN subset text,
  ADD COLUMN parallel text,
  ADD COLUMN badges text[],
  ADD COLUMN tournament text,
  ADD COLUMN theme text,
  ADD COLUMN front_orientation text,
  ADD COLUMN back_orientation text,
  ADD COLUMN is_wrapper_stored boolean NOT NULL DEFAULT false,
  ADD COLUMN autograph_type text,
  ADD COLUMN product_type text,
  ADD COLUMN available_from_date date,
  ADD COLUMN available_to_date date,
  ADD COLUMN print_run integer;

-- data migration
-- convert existing year values
UPDATE trading_cards
SET
  card_date = make_date(year, 1, 1),
  card_date_precision = 'year'
WHERE year IS NOT NULL;

-- preserve existing autograph information
UPDATE trading_cards
SET autograph_type =
  CASE
    WHEN is_autographed
      THEN 'Autographed - type unknown'
    ELSE 'Not autographed'
  END;

-- synchronize existing parent records
UPDATE items AS i
SET is_autographed =
  (tc.autograph_type <> 'Not autographed')
FROM trading_cards AS tc
WHERE i.id = tc.item_id
  AND i.is_autographed IS DISTINCT FROM
      (tc.autograph_type <> 'Not autographed');

-- make autograph classification mandatory
ALTER TABLE trading_cards
  ALTER COLUMN autograph_type SET NOT NULL,
  ALTER COLUMN autograph_type
    SET DEFAULT 'Not autographed';

-- remove columns whose data has been migrated.
ALTER TABLE trading_cards
  DROP COLUMN year,
  DROP COLUMN is_autographed;


/*
  To add trading_cards constraints and autograph synchronization functions
*/

-- card date precision
ALTER TABLE trading_cards
ADD CONSTRAINT chk_trading_cards_date_precision
CHECK (
  (card_date IS NULL AND card_date_precision IS NULL)
  OR (
    card_date IS NOT NULL
    AND card_date_precision IN ('year', 'month', 'day')
    AND (
      card_date_precision = 'day'
      OR (
        card_date_precision = 'month'
        AND EXTRACT(DAY FROM card_date) = 1
      )
      OR (
        card_date_precision = 'year'
        AND EXTRACT(MONTH FROM card_date) = 1
        AND EXTRACT(DAY FROM card_date) = 1
      )
    )
  )
);


-- card orientation
ALTER TABLE trading_cards
ADD CONSTRAINT chk_trading_cards_front_orientation
CHECK (
  front_orientation IS NULL
  OR front_orientation IN ('portrait', 'landscape')
);

ALTER TABLE trading_cards
ADD CONSTRAINT chk_trading_cards_back_orientation
CHECK (
  back_orientation IS NULL
  OR back_orientation IN ('portrait', 'landscape')
);


-- print run boundaries
ALTER TABLE trading_cards
ADD CONSTRAINT chk_trading_cards_print_run_positive
CHECK (
  print_run IS NULL OR print_run > 0
);


/*
  Topps NOW purchasing window

  April 4, 2016: launch of the original Topps NOW baseball program. 
  This is the minimum valid purchasing-window start.
*/
ALTER TABLE trading_cards
ADD CONSTRAINT chk_trading_cards_topps_now_start_date
CHECK (
  available_from_date IS NULL
  OR available_from_date >= DATE '2016-04-04'
);

-- Store the historical explanation in PostgreSQL metadata
COMMENT ON CONSTRAINT chk_trading_cards_topps_now_start_date
ON trading_cards
IS 'Minimum purchasing-window start date: April 4, 2016, the launch of the original Topps NOW baseball program.';

-- Both dates may be NULL. 
-- When both are present, the start date cannot be later than the end date.
ALTER TABLE trading_cards
ADD CONSTRAINT chk_trading_cards_availability_dates
CHECK (
  available_from_date IS NULL
  OR available_to_date IS NULL
  OR available_from_date <= available_to_date
);

/*
  Autograph synchronization function

  trading_cards.autograph_type is authoritative for trading cards. 
  The value 'Not autographed' maps to false; every other non-NULL value maps to true.
  Locking the parent items row serializes competing changes to the autograph status of the same collectible.
*/
CREATE FUNCTION sync_trading_card_autograph()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  UPDATE items
  SET is_autographed =
    (NEW.autograph_type <> 'Not autographed')
  WHERE id = NEW.item_id
    AND is_autographed IS DISTINCT FROM
      (NEW.autograph_type <> 'Not autographed');

  RETURN NEW;
END;
$$;


/*
  Autograph validation function

  Reject direct changes to items.is_autographed that
  contradict the trading card's autograph classification.
*/
CREATE FUNCTION validate_item_autograph()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_autograph_type text;
BEGIN
  SELECT tc.autograph_type
  INTO v_autograph_type
  FROM trading_cards AS tc
  WHERE tc.item_id = NEW.id
  FOR UPDATE OF tc;

  IF FOUND AND
     NEW.is_autographed IS DISTINCT FROM
       (v_autograph_type <> 'Not autographed')
  THEN
    RAISE EXCEPTION
      'Autograph status conflicts with trading card for item %',
      NEW.id
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;


-- Create autograph triggers.
-- Changes to the card classification synchronize the parent.
CREATE TRIGGER trg_sync_trading_card_autograph
AFTER INSERT OR UPDATE OF autograph_type
ON trading_cards
FOR EACH ROW
EXECUTE FUNCTION sync_trading_card_autograph();

-- direct parent updates are validated against the card
CREATE TRIGGER trg_validate_item_autograph
BEFORE UPDATE OF is_autographed
ON items
FOR EACH ROW
EXECUTE FUNCTION validate_item_autograph();

-- read-only consistency check
SELECT
  i.id,
  i.name,
  i.is_autographed,
  tc.autograph_type
FROM items AS i
JOIN trading_cards AS tc
  ON tc.item_id = i.id
WHERE i.is_autographed IS DISTINCT FROM
      (tc.autograph_type <> 'Not autographed');



-- 2026-11-19: 
-- To add trading_card columns: card_date_format, relic_type, thickness.
-- Include card_date validation with constraint chk_trading_cards_date_format
-- To treat facsimile signatures in trading cards as non-authentic autographs, and subsequent data update.
-- Include an update-autograph synchronization function to work between trading_cards.autogrpah_type and items.is_autographed.
-- To convert items.theme from text into text[].
-- add columns card_date, relic_type, thickness
ALTER TABLE trading_cards
  ADD COLUMN card_date_format text,
  ADD COLUMN relic_type text,
  ADD COLUMN thickness numeric NOT NULL DEFAULT 35;


-- NULL means the printed date format was not recorded
-- otherwise, the format must match card_date_precision
ALTER TABLE trading_cards
ADD CONSTRAINT chk_trading_cards_date_format
CHECK (
  card_date_format IS NULL
  OR (
    card_date_precision IS NOT NULL
    AND (
      (
        card_date_precision = 'year'
        AND card_date_format IN (
          'YYYY',
          'YY'
        )
      )
      OR (
        card_date_precision = 'month'
        AND card_date_format IN (
          'YYYY-MM',
          'MM/YYYY',
          'MM/YY'
        )
      )
      OR (
        card_date_precision = 'day'
        AND card_date_format IN (
          'YYYY-MM-DD',
          'MM/DD/YYYY',
          'MM/DD/YY',
          'DD/MM/YYYY',
          'DD/MM/YY'
        )
      )
    )
  )
);


-- thickness must be positive, units as points (pt)
-- NULL is prohibited by the column definition
ALTER TABLE trading_cards
ADD CONSTRAINT chk_trading_cards_thickness_positive
CHECK (thickness > 0);



-- trading_cards.autograph_type is authoritative for cards
-- 'Not autographed' and 'Facsimile' map to FALSE, 
-- all other non-NULL classifications map to TRUE

-- existing synchronization trigger remains unchanged
CREATE OR REPLACE FUNCTION sync_trading_card_autograph()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  UPDATE items
  SET is_autographed =
    (NEW.autograph_type NOT IN (
      'Not autographed',
      'Facsimile'
    ))
  WHERE id = NEW.item_id
    AND is_autographed IS DISTINCT FROM
      (NEW.autograph_type NOT IN (
        'Not autographed',
        'Facsimile'
      ));

  RETURN NEW;
END;
$$;


-- reject direct changes to items.is_autographed when they contradict the trading card's classification

-- existing validation trigger remains unchanged
CREATE OR REPLACE FUNCTION validate_item_autograph()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_autograph_type text;
BEGIN
  SELECT tc.autograph_type
  INTO v_autograph_type
  FROM trading_cards AS tc
  WHERE tc.item_id = NEW.id
  FOR UPDATE OF tc;

  IF FOUND AND
     NEW.is_autographed IS DISTINCT FROM
       (v_autograph_type NOT IN (
         'Not autographed',
         'Facsimile'
       ))
  THEN
    RAISE EXCEPTION
      'Autograph status conflicts with trading card for item %',
      NEW.id
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;


-- previously, facsimile signatures were interpreted as
-- autographed because they differed from 'Not autographed'

-- correct existing parent records under the new logic
UPDATE items AS i
SET is_autographed = FALSE
FROM trading_cards AS tc
WHERE i.id = tc.item_id
  AND tc.autograph_type = 'Facsimile'
  AND i.is_autographed IS DISTINCT FROM FALSE;


-- PostgreSQL text[] supports multiple themes per item
--
-- existing values:
--   'Baseball' -> {'Baseball'}
--   NULL       -> {}

-- existing strings are preserved as single elements
-- (comma-separated values are not automatically split)
-- remove any existing scalar text default before conversion
ALTER TABLE items
  ALTER COLUMN theme DROP DEFAULT;

ALTER TABLE items
  ALTER COLUMN theme TYPE text[]
  USING CASE
    WHEN theme IS NULL THEN ARRAY[]::text[]
    ELSE ARRAY[theme]
  END;

-- New records receive an empty array by default.
ALTER TABLE items
  ALTER COLUMN theme SET DEFAULT ARRAY[]::text[];

-- Prevent NULL arrays; use {} for items without themes.
ALTER TABLE items
  ALTER COLUMN theme SET NOT NULL;


-- extend card subject appearance order in card for a maximum of 4.
-- expands allowed subject order from 1–3 to 1–4
-- existing smallint column and uniqueness constraint remain unchanged
ALTER TABLE subject_appearances
  DROP CONSTRAINT chk_subject_order_range;

ALTER TABLE subject_appearances
  ADD CONSTRAINT chk_subject_order_range
  CHECK (subject_order BETWEEN 1 AND 4);


-- 2026-11-27:
-- Standardize constraint names in distribution_areas
ALTER TABLE public.distribution_areas
  RENAME CONSTRAINT regions_pkey
  TO distribution_areas_pkey;

ALTER TABLE public.distribution_areas
  RENAME CONSTRAINT regions_parent_code_fkey
  TO distribution_areas_parent_code_fkey;


-- Standardize constraint names in taxon_dist_areas
ALTER TABLE public.taxon_dist_areas
  RENAME CONSTRAINT taxon_regions_pkey
  TO taxon_dist_areas_pkey;

ALTER TABLE public.taxon_dist_areas
  RENAME CONSTRAINT taxon_regions_taxon_id_fkey
  TO taxon_dist_areas_taxon_id_fkey;

ALTER TABLE public.taxon_dist_areas
  RENAME CONSTRAINT taxon_regions_region_code_fkey
  TO taxon_dist_areas_area_code_fkey;


-- query to verify renaming
SELECT
  conrelid::regclass AS table_name,
  conname AS constraint_name,
  pg_get_constraintdef(oid) AS constraint_definition
FROM pg_constraint
WHERE conrelid IN (
  'public.distribution_areas'::regclass,
  'public.taxon_dist_areas'::regclass
)
ORDER BY table_name, constraint_name;


-- 2026-11-28:

-- Pre-migration validation:
-- Check whether any existing trading card records have a specified
-- card_date but no associated card_date_precision.
-- The query returned no rows, confirming that no existing records
-- violate the proposed constraint and no data correction is required.
SELECT
  item_id,
  title,
  card_date,
  card_date_precision
FROM public.trading_cards
WHERE card_date IS NOT NULL
  AND card_date_precision IS NULL;


-- Fix NULL handling in the trading card date precision constraint. 
-- A recorded card date must have an associated date precision.
ALTER TABLE public.trading_cards
  DROP CONSTRAINT chk_trading_cards_date_precision,
  ADD CONSTRAINT chk_trading_cards_date_precision
  CHECK (
    (card_date IS NULL AND card_date_precision IS NULL)
    OR (
      card_date IS NOT NULL
      AND card_date_precision IS NOT NULL
      AND card_date_precision IN ('year', 'month', 'day')
      AND (
        card_date_precision = 'day'
        OR (
          card_date_precision = 'month'
          AND EXTRACT(DAY FROM card_date) = 1
        )
        OR (
          card_date_precision = 'year'
          AND EXTRACT(MONTH FROM card_date) = 1
          AND EXTRACT(DAY FROM card_date) = 1
        )
      )
    )
  );
  
-- Standardize UUID generation using PostgreSQL's native gen_random_uuid() function.

-- existing UUID values and foreign key relationships preserved
ALTER TABLE public.card_subjects
  ALTER COLUMN id SET DEFAULT gen_random_uuid();

ALTER TABLE public.taxa
  ALTER COLUMN id SET DEFAULT gen_random_uuid();


-- Implement automatic maintenance of items.updated_at:

-- The existing DEFAULT now() initializes the timestamp upon insertion
-- but does not refresh it when an existing record is updated.
-- Pre-migration testing confirmed that updated_at remained unchanged
-- following an UPDATE operation.

-- Introduce a reusable trigger function and a BEFORE UPDATE trigger
-- to automatically refresh the modification timestamp.

-- This implementation tracks modifications to the items row itself.
-- Propagation of modifications from specialized collectible tables
-- is deferred to a separate implementation.

-- Automatically maintain the modification timestamp of items.
-- Refresh updated_at whenever an existing items row is updated.
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_items_set_updated_at
BEFORE UPDATE ON public.items
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();


-- 2026-11-29:
-- Remove the redundant index on taxon_dist_areas.taxon_id.

-- The composite primary key (taxon_id, area_code) already
-- provides an index supporting lookups by taxon_id.

-- Removing the separate index reduces unnecessary storage
-- and index maintenance overhead.

-- Retain the area_code index to support reverse lookups
-- of taxa by geographic distribution area.
DROP INDEX public.idx_taxon_dist_areas_taxon_id;


-- 2026-12-09:
-- Deferred enhancement: collectible-level timestamp maintenance.
-- The current updated_at automation applies to the items table.
-- Timestamp propagation from specialized collectible tables
-- has been identified as a future enhancement.
-- Implementation is deferred pending further evaluation of
-- cross-table operations and concurrency requirements.
-- Tracking Github issue: #2
-- No database schema changes introduced.


-- 2026/12/10:
-- Infrastructure incident: PostgreSQL collation version mismatch
-- (recorded version 153.120; actual version 153.121).
-- Diagnostic investigation identified 61 potentially affected indexes.
-- Seven application indexes and one migration-history index were
-- successfully rebuilt using REINDEX INDEX CONCURRENTLY.

-- Post-maintenance verification confirmed valid and ready index states.
-- Remediation of the remaining 53 identified managed indexes and the
-- database collation version refresh remain pending.
-- Development will continue with residual infrastructure risks acknowledged.
-- Complete investigation, diagnostic queries, findings, remediation
-- procedures, and follow-up actions documented in GitHub issue #N.
-- No logical schema changes introduced. No migration required.
