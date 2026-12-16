-- =============================================================================
-- Migration: Create daily_cash_records table
-- PRD Fase 3 — Task 3.1
--
-- Jalankan di Supabase SQL Editor setelah:
--   1. create_transactions_table.sql
--   2. add_business_date_to_orders.sql
-- =============================================================================

CREATE TABLE IF NOT EXISTS daily_cash_records (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

  -- Tanggal bisnis (unik per hari, cut-off 06:00 WIB)
  business_date DATE NOT NULL UNIQUE,

  -- Kas awal hari ini (diambil dari float_cash hari kemarin)
  opening_cash NUMERIC NOT NULL DEFAULT 0,

  -- Kas fisik aktual (diinput owner saat tutup kas)
  closing_cash_actual NUMERIC,

  -- Kas akhir menurut sistem: opening + penjualan_cash + pemasukan_cash - pengeluaran_cash
  closing_cash_expected NUMERIC,

  -- Selisih = actual - expected (positif = lebih, negatif = kurang)
  cash_variance NUMERIC,

  -- Uang yang disetor ke owner = actual - float_cash
  cash_deposited NUMERIC,

  -- Kas kembalian untuk hari besok (bisa diubah owner sebelum finalisasi)
  float_cash NUMERIC NOT NULL DEFAULT 200000,

  -- Status finalisasi — setelah final, semua kolom locked
  is_finalized BOOLEAN NOT NULL DEFAULT FALSE,
  finalized_at TIMESTAMPTZ,
  finalized_by UUID REFERENCES auth.users(id),

  notes TEXT,

  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_daily_cash_business_date
  ON daily_cash_records(business_date DESC);

-- Auto-update updated_at
DROP TRIGGER IF EXISTS daily_cash_updated_at ON daily_cash_records;
CREATE TRIGGER daily_cash_updated_at
  BEFORE UPDATE ON daily_cash_records
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- RLS
ALTER TABLE daily_cash_records ENABLE ROW LEVEL SECURITY;

-- Hanya admin/owner yang bisa baca dan tulis (enforced di Flutter via role check)
-- RLS cukup "authenticated" — akses per role dikontrol di Flutter layer
CREATE POLICY "daily_cash_select"
  ON daily_cash_records FOR SELECT
  TO authenticated USING (true);

CREATE POLICY "daily_cash_insert"
  ON daily_cash_records FOR INSERT
  TO authenticated WITH CHECK (true);

CREATE POLICY "daily_cash_update"
  ON daily_cash_records FOR UPDATE
  TO authenticated USING (true);

-- =============================================================================
-- Verifikasi
-- =============================================================================
-- SELECT * FROM daily_cash_records ORDER BY business_date DESC LIMIT 5;
