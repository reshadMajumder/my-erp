CREATE TABLE IF NOT EXISTS emi_assets (
  id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name               TEXT NOT NULL,
  category           TEXT NOT NULL DEFAULT 'electronics',
  vendor_or_lender   TEXT,
  purchase_date      DATE NOT NULL,
  total_price        NUMERIC(14,2) NOT NULL CHECK (total_price >= 0),
  down_payment       NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (down_payment >= 0),
  total_installments INT NOT NULL CHECK (total_installments >= 1),
  monthly_emi        NUMERIC(14,2) NOT NULL CHECK (monthly_emi >= 0),
  currency           TEXT NOT NULL DEFAULT 'USD',
  first_emi_date     DATE NOT NULL,
  notes              TEXT,
  created_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS emi_installments (
  id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  emi_asset_id       UUID NOT NULL REFERENCES emi_assets(id) ON DELETE CASCADE,
  installment_number INT NOT NULL CHECK (installment_number >= 1),
  due_date           DATE NOT NULL,
  amount             NUMERIC(14,2) NOT NULL CHECK (amount >= 0),
  status             TEXT NOT NULL DEFAULT 'pending',
  paid_at            DATE,
  payment_method     TEXT,
  notes              TEXT,
  created_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (emi_asset_id, installment_number)
);

CREATE INDEX IF NOT EXISTS idx_emi_installments_asset_num
  ON emi_installments (emi_asset_id, installment_number);
