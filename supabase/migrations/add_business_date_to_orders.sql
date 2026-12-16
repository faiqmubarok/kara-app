-- =============================================================================
-- Migration: Add business_date column to orders table
-- PRD Fase 1 — Task 1.3
--
-- Jalankan SETELAH create_transactions_table.sql
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Tambah kolom business_date (nullable dulu agar aman untuk data existing)
-- -----------------------------------------------------------------------------

ALTER TABLE orders
ADD COLUMN IF NOT EXISTS business_date DATE;

-- -----------------------------------------------------------------------------
-- 2. Isi business_date untuk semua data lama
--
--    Rumus: kalau jam created_at < 06:00 WIB (= 23:00 UTC hari sebelumnya),
--    masuk hari sebelumnya. Implementasi murni SQL di timezone Asia/Jakarta.
--
--    EXTRACT(HOUR FROM created_at AT TIME ZONE 'Asia/Jakarta') < 6
--    → DATE(created_at AT TIME ZONE 'Asia/Jakarta') - 1
--    else
--    → DATE(created_at AT TIME ZONE 'Asia/Jakarta')
-- -----------------------------------------------------------------------------

-- Set default business_date untuk data existing dengan cut-off jam 06:00 WIB
UPDATE orders
SET business_date = CASE
  WHEN EXTRACT(HOUR FROM created_at AT TIME ZONE 'Asia/Jakarta') < 6
    THEN (DATE(created_at AT TIME ZONE 'Asia/Jakarta') - INTERVAL '1 day')::DATE
  ELSE
    DATE(created_at AT TIME ZONE 'Asia/Jakarta')
  END
WHERE business_date IS NULL;

-- -----------------------------------------------------------------------------
-- 3. Set NOT NULL setelah semua data terisi
-- -----------------------------------------------------------------------------

ALTER TABLE orders
ALTER COLUMN business_date SET NOT NULL;

-- Set default untuk INSERT baru: bisa di-override oleh Flutter sebelum insert
-- Default ini sebagai jaring pengaman kalau Flutter tidak kirim business_date
ALTER TABLE orders
ALTER COLUMN business_date SET DEFAULT CURRENT_DATE;

-- -----------------------------------------------------------------------------
-- 4. Index
-- -----------------------------------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_orders_business_date
  ON orders(business_date);

-- Composite index untuk query laporan harian (business_date + status)
CREATE INDEX IF NOT EXISTS idx_orders_business_date_status
  ON orders(business_date, status);

-- -----------------------------------------------------------------------------
-- 5. Verifikasi
-- -----------------------------------------------------------------------------

-- SELECT
--   COUNT(*)                                        AS total_orders,
--   COUNT(*) FILTER (WHERE business_date IS NULL)   AS missing_business_date,
--   MIN(business_date)                              AS earliest,
--   MAX(business_date)                              AS latest
-- FROM orders;
