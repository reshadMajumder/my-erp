CREATE TABLE IF NOT EXISTS expenses (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id     UUID REFERENCES projects(id) ON DELETE CASCADE,
  scope          TEXT NOT NULL DEFAULT 'business_tool',
  title          TEXT NOT NULL,
  category       TEXT NOT NULL DEFAULT 'software_tool',
  amount         NUMERIC(12, 2) NOT NULL CHECK (amount >= 0),
  currency       TEXT NOT NULL DEFAULT 'USD',
  expense_date   DATE NOT NULL DEFAULT CURRENT_DATE,
  vendor         TEXT,
  payment_method TEXT,
  notes          TEXT,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_expenses_project_date
  ON expenses(project_id, expense_date DESC);
CREATE INDEX IF NOT EXISTS idx_expenses_scope_date
  ON expenses(scope, expense_date DESC);

CREATE TABLE IF NOT EXISTS income_entries (
  id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  source_type        TEXT NOT NULL DEFAULT 'part_time_salary',
  title              TEXT NOT NULL,
  employer_or_source TEXT,
  amount             NUMERIC(12, 2) NOT NULL CHECK (amount >= 0),
  currency           TEXT NOT NULL DEFAULT 'USD',
  status             TEXT NOT NULL DEFAULT 'received',
  received_date      DATE NOT NULL DEFAULT CURRENT_DATE,
  payment_method     TEXT,
  notes              TEXT,
  created_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_income_entries_date
  ON income_entries(received_date DESC);
