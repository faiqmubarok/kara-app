-- Hapus kolom trigger_type dari table promos
-- Semua promo sekarang otomatis muncul di keranjang, kasir yang pilih pakai atau tidak

ALTER TABLE promos DROP COLUMN IF EXISTS trigger_type;
