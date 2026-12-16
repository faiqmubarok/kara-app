-- =============================================================================
-- Migration: Create transactions table
-- PRD Fase 1 — Task 1.2 (revised: skip migrate dari expenses/incomes lama)
--
-- Jalankan file ini dulu, baru add_business_date_to_orders.sql
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Buat tabel transactions
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

  -- Type: income | expense | owner_withdrawal
  transaction_type TEXT NOT NULL
    CHECK (transaction_type IN ('income', 'expense', 'owner_withdrawal')),

  amount NUMERIC NOT NULL CHECK (amount > 0),
  description TEXT NOT NULL,

  -- Metode pembayaran: cash | qris | bank
  payment_method TEXT NOT NULL
    CHECK (payment_method IN ('cash', 'qris', 'bank')),

  -- Tanggal transaksi (dipilih user, bisa berbeda dengan created_at)
  transaction_date DATE NOT NULL,

  -- Tanggal bisnis (pakai cut-off jam 06:00 WIB)
  business_date DATE NOT NULL,

  created_by UUID REFERENCES auth.users(id),

  -- Soft delete — JANGAN hard delete transaksi keuangan
  deleted_at TIMESTAMPTZ,
  cancelled_reason TEXT,

  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Index untuk query utama
CREATE INDEX IF NOT EXISTS idx_transactions_business_date
  ON transactions(business_date);

CREATE INDEX IF NOT EXISTS idx_transactions_type_method
  ON transactions(transaction_type, payment_method);

-- Partial index: hanya row aktif (tidak soft-deleted)
CREATE INDEX IF NOT EXISTS idx_transactions_active
  ON transactions(business_date, transaction_type)
  WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_transactions_created_by
  ON transactions(created_by);

-- -----------------------------------------------------------------------------
-- 2. Migrate data dari expenses → transactions (kalau tabel expenses ada)
--    Kalau tidak ada, blok ini di-skip otomatis via DO block
-- -----------------------------------------------------------------------------

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'expenses'
  ) THEN
    INSERT INTO transactions (
      id, transaction_type, amount, description,
      payment_method, transaction_date, business_date,
      created_by, created_at, updated_at
    )
    SELECT
      id,
      'expense'    AS transaction_type,
      amount,
      description,
      'cash'       AS payment_method,
      expense_date AS transaction_date,
      expense_date AS business_date,
      cashier_id   AS created_by,
      created_at,
      created_at   AS updated_at
    FROM expenses
    ON CONFLICT (id) DO NOTHING;

    -- Rename tabel lama sebagai backup
    ALTER TABLE expenses RENAME TO expenses_legacy;
  END IF;
END;
$$;

-- -----------------------------------------------------------------------------
-- 3. Migrate data dari incomes → transactions (kalau tabel incomes ada)
-- -----------------------------------------------------------------------------

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'incomes'
  ) THEN
    INSERT INTO transactions (
      id, transaction_type, amount, description,
      payment_method, transaction_date, business_date,
      created_by, created_at, updated_at
    )
    SELECT
      id,
      'income'    AS transaction_type,
      amount,
      description,
      'cash'      AS payment_method,
      income_date AS transaction_date,
      income_date AS business_date,
      cashier_id  AS created_by,
      created_at,
      created_at  AS updated_at
    FROM incomes
    ON CONFLICT (id) DO NOTHING;

    -- Rename tabel lama sebagai backup
    ALTER TABLE incomes RENAME TO incomes_legacy;
  END IF;
END;
$$;

-- -----------------------------------------------------------------------------
-- 4. RLS Policies
-- -----------------------------------------------------------------------------

ALTER TABLE transactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "transactions_select" ON transactions;
DROP POLICY IF EXISTS "transactions_insert" ON transactions;
DROP POLICY IF EXISTS "transactions_update_own" ON transactions;

CREATE POLICY "transactions_select"
  ON transactions FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "transactions_insert"
  ON transactions FOR INSERT
  TO authenticated
  WITH CHECK (true);

CREATE POLICY "transactions_update_own"
  ON transactions FOR UPDATE
  TO authenticated
  USING (created_by = auth.uid());

-- -----------------------------------------------------------------------------
-- 5. Trigger: auto-update updated_at
-- -----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS transactions_updated_at ON transactions;

CREATE TRIGGER transactions_updated_at
  BEFORE UPDATE ON transactions
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();
