# PRD: SISTEM PELAPORAN KEUANGAN KARA COFFEE

**Version:** 1.1
**Last Updated:** 8 Desember 2026
**Status:** Planning Phase — Ready for Execution

---

## 1. PROBLEM STATEMENT

### **Konteks Bisnis**

KARA COFFEE adalah UMKM F&B di Karawang yang saat ini menggunakan aplikasi POS Flutter + Supabase untuk mencatat transaksi penjualan. Aplikasi existing sudah bisa:

- Mencatat pesanan (order) dengan HPP per item
- Input pengeluaran dan pemasukan sederhana
- Export Excel per bulan

### **Pain Points Owner**

1. **Tidak ada visibilitas harian** — Owner hanya bisa lihat laporan bulanan, tidak tahu omzet & laba hari ini.
2. **Rekonsiliasi kas manual** — Kas fisik vs sistem sering beda, harus hitung manual setiap hari.
3. **Pengeluaran tidak terstruktur** — Tidak tahu uang keluar dari mana (kas tunai, QRIS, bank).
4. **Tidak ada tutup buku** — Owner bingung berapa uang yang bisa diambil (dana owner) setelah dikurangi cadangan stok & operasional.
5. **Data lama bisa berubah** — Kalau harga produk atau HPP diubah, laporan bulan lalu ikut berubah.

### **Goal**

Membangun sistem pelaporan keuangan lengkap yang:

- Real-time, akurat, dan mudah dipahami owner non-akuntan
- Mendukung operasional harian (tutup kas, rekonsiliasi)
- Memberikan insight untuk keputusan bisnis (produk terlaris, pengeluaran terbesar)
- Compliance dengan aturan bisnis UMKM (pisahkan stok vs operasional, tracking kas vs QRIS)

---

## 2. REQUIREMENTS

### **Functional Requirements**

#### **F1: Transaksi Terpusat (Timeline)**

- Semua transaksi (pesanan, pengeluaran, pemasukan, penarikan owner) muncul dalam 1 timeline chronological
- Filter per bulan (dropdown select)
- Input cepat via FAB dengan 3 opsi: Pemasukan / Pengeluaran / Penarikan Owner
- Setiap transaksi mencatat: tanggal, nominal, deskripsi, payment method (Cash/QRIS/Bank), siapa yang input
- Transaksi bisa dibatalkan (soft delete) dengan alasan, tetap muncul di timeline dengan status "Dibatalkan"

#### **F2: Tutup Kas Harian**

- Sistem otomatis hitung kas akhir dari: kas awal + penjualan cash + pemasukan cash - pengeluaran cash
- Owner input kas fisik aktual, sistem tampilkan selisih
- Float cash (kas kembalian) bisa diatur owner, default Rp 200.000
- Setelah finalisasi, data locked dan tidak bisa diubah
- Business date menggunakan cut-off jam 06:00 WIB (transaksi sebelum jam 6 pagi masuk hari kemarin)

#### **F3: Report Harian**

- Tombol per tanggal di timeline
- Modal preview menampilkan:
  - Ringkasan: omzet, jumlah transaksi, item terjual, laba kotor, laba bersih
  - Penjualan per produk (qty, omzet, HPP, laba)
  - Penerimaan per metode bayar (Cash, QRIS)
  - Pengeluaran & pemasukan hari itu
  - Rekonsiliasi kas (awal, penjualan, pengeluaran, akhir, selisih)
  - Saldo QRIS (penjualan QRIS - pengeluaran QRIS)
- Export ke PDF

#### **F4: Tab Keuangan (Admin Only)**

- Kartu statistik: omzet, laba kotor, pengeluaran, laba bersih (periode custom via date picker)
- Posisi uang real-time:
  - Cash di tangan (sum dari semua transaksi cash)
  - Saldo QRIS/Gopay (sum dari semua transaksi QRIS)
- Export periode ke Excel/PDF dengan sheets:
  - Ringkasan
  - Detail Transaksi
  - Rekap Pengeluaran (ranking, frekuensi, persentase)
  - Penarikan Owner

#### **F5: Role & Access Control**

- **Kasir:** Lihat & kelola pesanan, input pesanan baru, tidak bisa akses laporan keuangan
- **Admin/Owner:** Semua akses kasir + tab Transaksi (Timeline & Keuangan)

#### **F6: Integritas Data**

- HPP (unit_cost) dan kategori produk (category_name) di-snapshot saat transaksi
- Hanya order dengan status `completed` yang dihitung sebagai omzet
- Order `cancelled` tidak dihitung di laporan
- Pengeluaran yang dibatalkan tidak dihitung, tapi tetap terlihat di riwayat
- Penarikan owner TIDAK mengurangi laba bersih (bukan biaya operasional)

### **Non-Functional Requirements**

- **Performance:** Report harian < 2 detik untuk data 1 hari (~100 transaksi)
- **Timezone:** Semua kalkulasi date menggunakan Asia/Jakarta (UTC+7)
- **Data Safety:** Soft delete untuk semua transaksi keuangan (tidak ada hard delete)
- **Offline:** Tidak wajib support offline (membutuhkan internet)
- **Mobile First:** Optimized untuk layar 5-6 inch (kasir/owner pakai HP)

---

## 3. DATA MODEL

### **A. Schema Changes**

#### **NEW: `transactions` Table**

```sql
CREATE TABLE transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

  -- Type: income, expense, owner_withdrawal
  transaction_type TEXT NOT NULL
    CHECK (transaction_type IN ('income', 'expense', 'owner_withdrawal')),

  amount NUMERIC NOT NULL CHECK (amount > 0),
  description TEXT NOT NULL,

  -- Payment method: cash, qris, bank
  payment_method TEXT NOT NULL
    CHECK (payment_method IN ('cash', 'qris', 'bank')),

  transaction_date DATE NOT NULL,
  business_date DATE NOT NULL, -- For cut-off logic

  created_by UUID REFERENCES auth.users(id),

  -- Soft delete
  deleted_at TIMESTAMPTZ,
  cancelled_reason TEXT,

  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_transactions_business_date ON transactions(business_date);
CREATE INDEX idx_transactions_type_method ON transactions(transaction_type, payment_method);
CREATE INDEX idx_transactions_deleted ON transactions(deleted_at) WHERE deleted_at IS NULL;
```

#### **NEW: `daily_cash_records` Table**

```sql
CREATE TABLE daily_cash_records (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_date DATE NOT NULL UNIQUE,

  -- Kas awal hari ini (dari float_cash kemarin)
  opening_cash NUMERIC NOT NULL DEFAULT 0,

  -- Kas fisik aktual (input owner saat tutup)
  closing_cash_actual NUMERIC,

  -- Kas fisik expected (dari sistem)
  closing_cash_expected NUMERIC,

  -- Selisih (actual - expected)
  cash_variance NUMERIC,

  -- Yang disetor ke owner (actual - float_cash)
  cash_deposited NUMERIC,

  -- Kas kembalian untuk hari besok (bisa diubah owner)
  float_cash NUMERIC NOT NULL DEFAULT 200000,

  -- Status finalisasi
  is_finalized BOOLEAN DEFAULT FALSE,
  finalized_at TIMESTAMPTZ,
  finalized_by UUID REFERENCES auth.users(id),

  notes TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_daily_cash_business_date ON daily_cash_records(business_date);
```

#### **MODIFY: `orders` Table**

```sql
-- Tambah kolom business_date
ALTER TABLE orders
ADD COLUMN business_date DATE;

-- Set default business_date untuk data existing
UPDATE orders
SET business_date = DATE(created_at AT TIME ZONE 'Asia/Jakarta');

-- Set NOT NULL setelah data migrasi
ALTER TABLE orders
ALTER COLUMN business_date SET NOT NULL;

CREATE INDEX idx_orders_business_date ON orders(business_date);
```

#### **MODIFY: `orders.items` JSONB Structure**

```json
{
  "product_id": "uuid",
  "product_name": "Kopi Susu",
  "category_id": "uuid", // ← TAMBAH
  "category_name": "Minuman", // ← TAMBAH
  "variant_summary": "Large, Ice",
  "addon_summary": "Extra Shot",
  "quantity": 2,
  "unit_price": 25000,
  "unit_cost": 10000,
  "subtotal": 50000,
  "cost_total": 20000
}
```

#### **MIGRATION PLAN: `expenses` & `incomes` → `transactions`**

```sql
-- Step 1: Migrate expenses
INSERT INTO transactions (
  id, transaction_type, amount, description,
  payment_method, transaction_date, business_date,
  created_by, created_at
)
SELECT
  id,
  'expense' AS transaction_type,
  amount,
  description,
  'cash' AS payment_method, -- Default untuk data lama
  expense_date AS transaction_date,
  expense_date AS business_date,
  cashier_id AS created_by,
  created_at
FROM expenses;

-- Step 2: Migrate incomes
INSERT INTO transactions (
  id, transaction_type, amount, description,
  payment_method, transaction_date, business_date,
  created_by, created_at
)
SELECT
  id,
  'income' AS transaction_type,
  amount,
  description,
  'cash' AS payment_method, -- Default untuk data lama
  income_date AS transaction_date,
  income_date AS business_date,
  cashier_id AS created_by,
  created_at
FROM incomes;

-- Step 3: Rename old tables (backup)
ALTER TABLE expenses RENAME TO expenses_legacy;
ALTER TABLE incomes RENAME TO incomes_legacy;

-- Step 4: Update RLS policies untuk transactions
ALTER TABLE transactions ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Authenticated users can read transactions"
  ON transactions FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "Authenticated users can insert transactions"
  ON transactions FOR INSERT
  TO authenticated
  WITH CHECK (true);

CREATE POLICY "Authenticated users can update own transactions"
  ON transactions FOR UPDATE
  TO authenticated
  USING (created_by = auth.uid());
```

---

### **B. ER Diagram (Text)**

```
┌─────────────┐          ┌──────────────┐
│   orders    │          │ transactions │
├─────────────┤          ├──────────────┤
│ id (PK)     │          │ id (PK)      │
│ order_num   │          │ type         │
│ items JSONB │◄────┐    │ amount       │
│ total       │     │    │ description  │
│ payment_met │     │    │ payment_met  │
│ business_dt │     │    │ business_dt  │
│ status      │     │    │ deleted_at   │
└─────────────┘     │    └──────────────┘
                    │
                    │    ┌───────────────────┐
                    │    │ daily_cash_rec    │
                    └────┤───────────────────┤
                         │ id (PK)           │
                         │ business_date (UK)│
                         │ opening_cash      │
                         │ closing_cash_act  │
                         │ closing_cash_exp  │
                         │ float_cash        │
                         │ is_finalized      │
                         └───────────────────┘
```

### **C. Existing Tables (Reference)**

Schema tabel yang sudah ada di database. Execution agent perlu tahu ini untuk query/join yang benar.

#### **`products` Table**

```sql
CREATE TABLE products (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  description TEXT,
  price NUMERIC NOT NULL,
  cost_price NUMERIC DEFAULT 0,        -- HPP base produk
  image_url TEXT,
  category_id UUID REFERENCES categories(id),
  variant_groups JSONB DEFAULT '[]',   -- Array VariantGroup
  add_ons JSONB DEFAULT '[]',          -- Array AddOn
  deleted_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT NOW()
);
```

#### **`categories` Table**

```sql
CREATE TABLE categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  "order" INT NOT NULL,
  deleted_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT NOW()
);
```

#### **`profiles` Table**

```sql
CREATE TABLE profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id),
  role TEXT NOT NULL DEFAULT 'cashier'
    CHECK (role IN ('admin', 'cashier')),
  created_at TIMESTAMPTZ DEFAULT NOW()
);
```

#### **`promos` Table**

```sql
CREATE TABLE promos (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  description TEXT DEFAULT '',
  discount_type TEXT NOT NULL
    CHECK (discount_type IN ('percent', 'fixed')),
  discount_value NUMERIC NOT NULL,
  max_discount NUMERIC,
  min_subtotal NUMERIC DEFAULT 0,
  scope JSONB DEFAULT '{"product_ids":[],"category_ids":[],"require_all_products":false}',
  valid_from TIMESTAMPTZ,
  valid_until TIMESTAMPTZ,
  max_usage INT,
  usage_count INT DEFAULT 0,
  deleted_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT NOW()
);
```

#### **`orders` Table (existing, sebelum modifikasi)**

```sql
CREATE TABLE orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_number TEXT NOT NULL,
  cashier_id UUID REFERENCES auth.users,
  cashier_name TEXT,
  customer_name TEXT,
  table_number TEXT,
  status TEXT NOT NULL DEFAULT 'processing'
    CHECK (status IN ('processing', 'completed', 'cancelled')),
  items JSONB NOT NULL DEFAULT '[]',  -- Array OrderItem (snapshot HPP sudah ada)
  subtotal NUMERIC NOT NULL,
  discount_amount NUMERIC DEFAULT 0,
  promo_id UUID,
  promo_name TEXT,
  total NUMERIC NOT NULL,
  payment_method TEXT NOT NULL DEFAULT 'cash'
    CHECK (payment_method IN ('cash', 'qris')),
  cash_tendered NUMERIC,
  change_amount NUMERIC,
  notes TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  completed_at TIMESTAMPTZ,
  cancelled_at TIMESTAMPTZ
  -- business_date DATE akan ditambah di Fase 1
);
```

**Catatan penting `orders.items` JSONB saat ini:**

- `unit_cost` dan `cost_total` sudah ada (snapshot HPP) ✅
- `category_id` dan `category_name` **belum ada** → ditambah di Fase 5

---

## 4. UI/UX FLOW

### **A. Navigation Structure**

#### **Kasir (Bottom Nav)**

```
┌─────────────────────────────────┐
│  🛒 Pesanan  │  ⚙️ Pengaturan   │
└─────────────────────────────────┘
```

#### **Admin/Owner (Bottom Nav + Top Tab)**

```
Bottom Navigation:
┌───────────────────────────────────┐
│ 📋 Transaksi │ ⚙️ Pengaturan     │
└───────────────────────────────────┘
        ↓
   (di Transaksi)

Top Tabs (TabBar):
┌───────────────────────────────────┐
│ [Transaksi] [Keuangan]            │
└───────────────────────────────────┘
      ↓            ↓
  Timeline     Statistik
  Gabungan     & Posisi Uang
```

**Penjelasan:**

- Bottom nav cuma 2: **Transaksi** dan **Pengaturan**
- Saat tap **Transaksi**, muncul **TabBar** di atas dengan 2 tab:
  1. **Tab Transaksi** (Timeline gabungan order + expense + income + withdrawal)
  2. **Tab Keuangan** (Statistik periode + Posisi uang real-time)
- Mirip dengan `orders_screen.dart` yang sekarang (ada tab Pesanan/Keuangan)

---

### **B. Screen Details**

#### **Screen 1: Pesanan (Kasir)**

```
┌─────────────────────────────────────┐
│  Pesanan                      ⚙️    │
├─────────────────────────────────────┤
│  [Select Bulan: Jan 2025 ▼]        │
│  [Filter: Semua ▼] [Diproses]      │
│      [Selesai] [Dibatalkan]        │
├─────────────────────────────────────┤
│                                     │
│  ┌─────────────────────────────────┐
│  │ 👤 Budi Santoso                 │
│  │ #ORD-20250115-1430              │
│  │ Rp 75.000  •  💵 Cash           │
│  │ ───────────────────────────────│
│  │ 2× Kopi Susu, 1× Nasi Goreng   │
│  │ 15:30  •  ✅ Selesai            │
│  └─────────────────────────────────┘
│                                     │
│  ┌─────────────────────────────────┐
│  │ 👤 (Tanpa Nama)                 │
│  │ #ORD-20250115-1215              │
│  │ Rp 25.000  •  📱 QRIS           │
│  │ ───────────────────────────────│
│  │ 1× Es Teh Manis                 │
│  │ 12:15  •  🟡 Diproses           │
│  │                                 │
│  │ [Tandai Selesai] [Batalkan]    │
│  └─────────────────────────────────┘
│                                     │
└─────────────────────────────────────┘

[Tap card → Bottom Modal Detail]
```

**Bottom Modal - Detail Pesanan:**

```
┌─────────────────────────────────────┐
│  Detail Pesanan                     │
├─────────────────────────────────────┤
│  #ORD-20250115-1430                 │
│  Budi Santoso  •  Meja 5            │
│                                     │
│  ┌─────────────────────────────────┐
│  │ 2× Kopi Susu        Rp 50.000   │
│  │    Large, Ice, Extra Shot       │
│  │ 1× Nasi Goreng      Rp 25.000   │
│  └─────────────────────────────────┘
│                                     │
│  Subtotal:            Rp 75.000     │
│  Total:               Rp 75.000     │
│                                     │
│  💵 Cash  •  Bayar: Rp 100.000      │
│           •  Kembali: Rp 25.000     │
│                                     │
│  ───────────────────────────────────│
│  Dibuat: 15 Jan 2025, 14:30         │
│  Kasir: Siti                        │
│  Selesai: 15 Jan 2025, 15:30        │
│                                     │
│  [Tutup]                            │
└─────────────────────────────────────┘
```

---

#### **Screen 2A: Transaksi → Tab "Transaksi" (Admin)**

```
┌─────────────────────────────────────┐
│  Transaksi                    ⚙️    │
├─────────────────────────────────────┤
│  [Transaksi] [Keuangan]  ← TabBar   │
├─────────────────────────────────────┤
│  [Select Bulan: Jan 2025 ▼]        │
│  [📤 Export Bulan]                  │
├─────────────────────────────────────┤
│                                     │
│  ┌─────────────────────────────────┐
│  │ 📅 15 Januari 2025              │
│  │             [📄 Report Harian]  │ ← PDF
│  ├─────────────────────────────────┤
│  │ 15:30  Pesanan #ORD-1430        │
│  │ Budi Santoso • Rp 75k • 💵     │
│  ├─────────────────────────────────┤
│  │ 14:00  Pengeluaran              │
│  │ Beli Susu UHT • -Rp 150k • 💵  │
│  ├─────────────────────────────────┤
│  │ 10:30  Pemasukan (Modal)        │
│  │ Top-up Kas • +Rp 500k • 💵     │
│  ├─────────────────────────────────┤
│  │ 09:00  Penarikan Owner          │
│  │ Gaji Bulanan • -Rp 2jt • 📱    │
│  └─────────────────────────────────┘
│                                     │
│  ┌─────────────────────────────────┐
│  │ 📅 14 Januari 2025              │
│  │             [📄 Report Harian]  │
│  ├─────────────────────────────────┤
│  │ ...                             │
│  └─────────────────────────────────┘
│                                     │
│           [🔵 FAB: +]               │
└─────────────────────────────────────┘

[FAB Popup Menu:]
- 💵 Input Pemasukan
- 📤 Input Pengeluaran
- 👤 Penarikan Owner
```

**Bottom Modal - Input Transaksi:**

```
┌─────────────────────────────────────┐
│  Input Pengeluaran            [×]   │
├─────────────────────────────────────┤
│  Nominal *                          │
│  ┌─────────────────────────────────┐
│  │ Rp [____________]               │
│  └─────────────────────────────────┘
│                                     │
│  Deskripsi *                        │
│  ┌─────────────────────────────────┐
│  │ [Beli Susu UHT        ] 🔽     │ ← Autocomplete
│  └─────────────────────────────────┘
│  Riwayat:                           │
│  • Beli Susu UHT (3× terakhir)      │
│  • Beli Gula Pasir (2× terakhir)    │
│                                     │
│  Metode Pembayaran *                │
│  [💵 Cash] [📱 QRIS] [🏦 Bank]     │
│                                     │
│  Tanggal                            │
│  [15 Jan 2025 ▼]                    │
│                                     │
│  [Simpan]                           │
└─────────────────────────────────────┘
```

**Modal - Report Harian:**

```
┌─────────────────────────────────────┐
│  Laporan Harian 15 Jan 2025   [×]   │
│                      [📤 Export PDF] │
├─────────────────────────────────────┤
│  📊 RINGKASAN                       │
│  ┌─────────────────────────────────┐
│  │ Omzet:        Rp 1.500.000      │
│  │ Transaksi:    25                │
│  │ Item Terjual: 48                │
│  │ Laba Kotor:   Rp 900.000        │
│  │ Pengeluaran:  Rp 200.000        │
│  │ Laba Bersih:  Rp 700.000        │
│  └─────────────────────────────────┘
│                                     │
│  💰 REKONSILIASI KAS                │
│  ┌─────────────────────────────────┐
│  │ Kas Awal:         Rp 200.000    │
│  │ Penjualan Cash:   Rp 1.000.000  │
│  │ Pemasukan Cash:   Rp 300.000    │
│  │ Pengeluaran Cash: -Rp 200.000   │
│  │ ─────────────────────────────── │
│  │ Kas Akhir (Sistem): Rp 1.300k   │
│  │ Kas Fisik Aktual:   Rp 1.300k   │
│  │ Selisih:            Rp 0 ✅     │
│  │ ─────────────────────────────── │
│  │ Disetor ke Owner:  Rp 1.100k    │
│  └─────────────────────────────────┘
│                                     │
│  📱 SALDO QRIS                      │
│  ┌─────────────────────────────────┐
│  │ Penjualan QRIS:   Rp 500.000    │
│  │ Pengeluaran QRIS: Rp 0          │
│  │ ─────────────────────────────── │
│  │ Saldo QRIS:       Rp 500.000    │
│  └─────────────────────────────────┘
│                                     │
│  🛒 PENJUALAN PER PRODUK (Top 5)    │
│  ┌─────────────────────────────────┐
│  │ 1. Kopi Susu (20×)   Rp 500k    │
│  │    HPP: Rp 200k • Laba: Rp 300k │
│  │ 2. Es Teh (15×)      Rp 225k    │
│  │    HPP: Rp 90k • Laba: Rp 135k  │
│  │ ... [Lihat Semua]               │
│  └─────────────────────────────────┘
│                                     │
│  [Tutup Kas Harian]                 │
└─────────────────────────────────────┘
```

**Modal - Tutup Kas Harian:**

```
┌─────────────────────────────────────┐
│  Tutup Kas Harian 15 Jan 2025 [×]   │
├─────────────────────────────────────┤
│  💰 REKAPITULASI                    │
│  ┌─────────────────────────────────┐
│  │ Kas Awal:         Rp 200.000    │
│  │ Penjualan Cash:   Rp 1.000.000  │
│  │ Pemasukan Cash:   Rp 300.000    │
│  │ Pengeluaran Cash: -Rp 200.000   │
│  │ ─────────────────────────────── │
│  │ Kas Akhir (Sistem): Rp 1.300k   │
│  └─────────────────────────────────┘
│                                     │
│  ✍️ INPUT MANUAL                    │
│  ┌─────────────────────────────────┐
│  │ Kas Fisik Aktual: *             │
│  │ Rp [1.300.000____]              │
│  │                                 │
│  │ Kas Kembalian Besok:            │
│  │ Rp [200.000_____] [Ubah]        │
│  └─────────────────────────────────┘
│                                     │
│  📊 HASIL                           │
│  ┌─────────────────────────────────┐
│  │ Selisih:          Rp 0 ✅       │
│  │ Disetor ke Owner: Rp 1.100.000  │
│  └─────────────────────────────────┘
│                                     │
│  Catatan (opsional):                │
│  [______________________________]  │
│                                     │
│  [Finalisasi Tutup Kas]             │
└─────────────────────────────────────┘
```

---

#### **Screen 2B: Transaksi → Tab "Keuangan" (Admin)**

```
┌─────────────────────────────────────┐
│  Transaksi                    ⚙️    │
├─────────────────────────────────────┤
│  [Transaksi] [Keuangan]  ← TabBar   │
├─────────────────────────────────────┤
│  Periode: [1 Jan ▼] - [15 Jan ▼]   │
│  [📤 Export Periode]                │
├─────────────────────────────────────┤
│                                     │
│  📊 STATISTIK PERIODE               │
│  ┌─────────────────────────────────┐
│  │ Omzet:         Rp 15.000.000    │
│  │ Laba Kotor:    Rp 9.000.000     │
│  │ Pengeluaran:   Rp 3.000.000     │
│  │ Laba Bersih:   Rp 6.000.000     │
│  └─────────────────────────────────┘
│                                     │
│  💰 POSISI UANG (Real-time)         │
│  ┌─────────────────────────────────┐
│  │ 💵 Cash di Tangan:              │
│  │    Rp 2.500.000                 │
│  │                                 │
│  │ 📱 Saldo QRIS (Gopay):          │
│  │    Rp 5.200.000                 │
│  └─────────────────────────────────┘
│                                     │
│  🛒 PENJUALAN PER PRODUK            │
│  ┌─────────────────────────────────┐
│  │ 1. Kopi Susu (250×)  Rp 6.250k  │
│  │ 2. Es Teh (180×)     Rp 2.700k  │
│  │ 3. Nasi Goreng (90×) Rp 2.250k  │
│  │ ... [Lihat Semua]               │
│  └─────────────────────────────────┘
│                                     │
│  📤 PENGELUARAN TERBESAR            │
│  ┌─────────────────────────────────┐
│  │ 1. Beli Susu (12×)   Rp 1.800k  │
│  │ 2. Gaji Karyawan     Rp 500k    │
│  │ 3. Listrik & Air     Rp 300k    │
│  │ ... [Lihat Semua]               │
│  └─────────────────────────────────┘
│                                     │
└─────────────────────────────────────┘
```

---

## 5. BUSINESS LOGIC

### **A. Business Date (Cut-off Logic)**

```dart
// helpers/date_helper.dart
DateTime getBusinessDate(DateTime timestamp) {
  // Convert ke WIB
  final wib = timestamp.toUtc().add(Duration(hours: 7));

  // Jika sebelum jam 6 pagi, masuk hari kemarin
  if (wib.hour < 6) {
    return DateTime(wib.year, wib.month, wib.day - 1);
  }

  return DateTime(wib.year, wib.month, wib.day);
}

// Contoh:
// 2025-01-16 01:00 WIB → business_date = 2025-01-15
// 2025-01-16 06:00 WIB → business_date = 2025-01-16
```

### **B. Kalkulasi Laba Harian**

```dart
class DailyReport {
  // Data sources
  final List<Order> orders;           // status = completed
  final List<Transaction> transactions;
  final DailyCashRecord? cashRecord;

  // === RINGKASAN ===

  double get revenue =>
    orders.fold(0, (sum, o) => sum + o.total);

  int get transactionCount => orders.length;

  int get itemsSold =>
    orders.fold(0, (sum, o) => sum + o.items.fold(0, (s, i) => s + i.quantity));

  double get totalCost =>
    orders.fold(0, (sum, o) => sum + o.totalCost);

  double get grossProfit => revenue - totalCost;

  double get expenses =>
    transactions
      .where((t) => t.type == 'expense' && t.deletedAt == null)
      .fold(0, (sum, t) => sum + t.amount);

  double get netProfit => grossProfit - expenses;

  // === REKONSILIASI KAS ===

  double get openingCash => cashRecord?.openingCash ?? 0;

  double get salesCash =>
    orders
      .where((o) => o.paymentMethod == 'cash')
      .fold(0, (sum, o) => sum + o.total);

  double get incomeCash =>
    transactions
      .where((t) => t.type == 'income' && t.paymentMethod == 'cash')
      .fold(0, (sum, t) => sum + t.amount);

  double get expenseCash =>
    transactions
      .where((t) => t.type == 'expense' && t.paymentMethod == 'cash')
      .fold(0, (sum, t) => sum + t.amount);

  double get closingCashExpected =>
    openingCash + salesCash + incomeCash - expenseCash;

  double? get closingCashActual => cashRecord?.closingCashActual;

  double? get cashVariance =>
    closingCashActual != null
      ? closingCashActual! - closingCashExpected
      : null;

  // === SALDO QRIS ===

  double get salesQris =>
    orders
      .where((o) => o.paymentMethod == 'qris')
      .fold(0, (sum, o) => sum + o.total);

  double get incomeQris =>
    transactions
      .where((t) => t.type == 'income' && t.paymentMethod == 'qris')
      .fold(0, (sum, t) => sum + t.amount);

  double get expenseQris =>
    transactions
      .where((t) => t.type == 'expense' && t.paymentMethod == 'qris')
      .fold(0, (sum, t) => sum + t.amount);

  double get qrisBalance => salesQris + incomeQris - expenseQris;
}
```

### **C. Posisi Uang Real-time**

```dart
class FinancialPosition {
  // Hitung dari SEMUA transaksi (all-time)

  double get cashOnHand {
    final allOrders = /* fetch all completed orders */;
    final allTransactions = /* fetch all non-deleted transactions */;

    final salesCash = allOrders
      .where((o) => o.paymentMethod == 'cash')
      .fold(0, (sum, o) => sum + o.total);

    final incomeCash = allTransactions
      .where((t) => t.type == 'income' && t.paymentMethod == 'cash')
      .fold(0, (sum, t) => sum + t.amount);

    final expenseCash = allTransactions
      .where((t) => t.type == 'expense' && t.paymentMethod == 'cash')
      .fold(0, (sum, t) => sum + t.amount);

    final withdrawalCash = allTransactions
      .where((t) => t.type == 'owner_withdrawal' && t.paymentMethod == 'cash')
      .fold(0, (sum, t) => sum + t.amount);

    return salesCash + incomeCash - expenseCash - withdrawalCash;
  }

  double get qrisBalance {
    // Same logic tapi filter payment_method = 'qris'
    // ...
  }
}
```

### **D. Dana Tersedia Owner (Out of Scope untuk MVP)**

Rumus dari brief PDF, disimpan di sini sebagai referensi implementasi future.

```dart
// Untuk referensi fase selanjutnya (bukan MVP)
class OwnerFunds {
  final double totalCash;         // Cash on hand
  final double totalQris;         // QRIS balance
  final double totalBank;         // Bank balance (manual input owner)
  final double openingInventory;  // Persediaan awal (manual input owner)
  final double depreciation;      // Penyusutan peralatan (manual input owner)
  final double outstandingDebt;   // Kewajiban belum dibayar (manual input, default 0)
  final double stockReserve;      // Cadangan belanja stok (manual input owner)
  final double opexReserve;       // Cadangan biaya operasional (manual input owner)

  double get totalAvailable => totalCash + totalQris + totalBank;

  double get availableForOwner =>
    totalAvailable - outstandingDebt - stockReserve - opexReserve;
}
```

**Kenapa out of scope untuk MVP:**

- Butuh input manual owner untuk 5+ variabel (persediaan, penyusutan, kewajiban, 2 cadangan)
- Kompleksitas tinggi: snapshot per periode, locked setelah finalized, tidak berubah walau ada data diedit setelahnya
- Owner bisa hitung manual dulu dari report bulanan yang sudah ada

---

## 6. TASK BREAKDOWN

### **FASE 1: Transaksi Terpusat & Business Date (Foundational)**

**Prioritas: CRITICAL (foundation untuk fase lain)**

#### **Task 1.1: Setup Timezone Helper**

- Create `lib/helpers/date_helper.dart`
- Implement `getBusinessDate(DateTime)` dengan cut-off jam 6 WIB
- Unit test untuk edge cases (00:00, 05:59, 06:00, 23:59)
- **Demo:** Bisa convert timestamp ke business date dengan benar

#### **Task 1.2: Migration - Create `transactions` Table**

- Create migration file `create_transactions_table.sql`
- Migrate data dari `expenses` → `transactions` (type = 'expense')
- Migrate data dari `incomes` → `transactions` (type = 'income')
- Rename old tables ke `expenses_legacy`, `incomes_legacy`
- Setup RLS policies
- **Demo:** Data lama tetap ada, bisa query dari `transactions`

#### **Task 1.3: Migration - Add `business_date` to `orders`**

- Add column `business_date` ke `orders` (nullable dulu)
- Update existing orders: `business_date = getBusinessDate(created_at)`
- Set `business_date` NOT NULL
- Create index `idx_orders_business_date`
- **Demo:** Semua order punya business_date, query by business_date < 2 detik

#### **Task 1.4: Transaction Model & Service**

- Create `lib/models/transaction.dart` (Transaction class)
- Create `lib/services/transaction_service.dart` (CRUD operations)
- Support soft delete (`deleted_at`, `cancelled_reason`)
- **Demo:** Bisa create/read/update/delete transaction dari Dart

#### **Task 1.5: Update Order Service - Business Date**

- Modify `OrderService.createOrder()` → auto-set `business_date` saat create
- Update `fetchByMonth()` → pakai `business_date` bukan `created_at`
- **Demo:** Order baru punya business_date otomatis, query pakai business_date

---

### **FASE 2: Timeline Transaksi & Input Cepat (UI Core)**

**Prioritas: HIGH (admin butuh ini untuk operasional harian)**

#### **Task 2.1: Timeline Screen (Admin - Tab Transaksi)**

- Create `lib/screens/transactions/transactions_screen.dart`
- Pakai TabBar dengan 2 tabs: "Transaksi" dan "Keuangan"
- Tab "Transaksi": Select bulan + tombol Export + Timeline gabungan
- **Timeline Implementation:**
  - Fetch `orders` by `business_date` range bulan terpilih (status = completed)
  - Fetch `transactions` by `business_date` range bulan terpilih (deleted_at IS NULL + yang deleted tetap muncul dengan flag)
  - Buat sealed class `TimelineEntry` dengan subtypes `OrderEntry` dan `TransactionEntry`
  - Merge kedua list, sort by `created_at` descending
  - Group by `business_date`, tampilkan date header per tanggal dengan tombol "Report Harian"
- Icon payment method: 💵 Cash, 📱 QRIS, 🏦 Bank
- Filter bulan pakai dropdown select (bukan date picker)
- **Demo:** Bisa lihat semua transaksi 1 bulan, terurut by time, group by business_date

#### **Task 2.2: FAB Input Transaksi**

- FAB dengan 3 opsi popup: Pemasukan / Pengeluaran / Penarikan Owner
- Bottom modal form input (amount, description, payment method, date)
- **Autocomplete description:**
  - Query distinct `description` dari `transactions` where `transaction_type` = tipe yang sedang di-input, order by `created_at` DESC, limit 50
  - Filter live saat user mengetik dengan `toLowerCase().contains()`
  - Tampilkan max 5 suggestions dengan frekuensi (contoh: "Beli Susu UHT (3×)")
  - Cache hasil query ke memory untuk performa (refresh saat modal dibuka)
- **Demo:** Bisa input transaksi baru dalam < 10 detik, autocomplete muncul setelah 1 karakter diketik

#### **Task 2.3: Transaction Detail Modal**

- Tap transaksi → bottom modal detail
- Tampilkan semua info (amount, description, payment method, timestamp, created by)
- Tombol "Batalkan" (soft delete dengan alasan)
- **Demo:** Bisa lihat detail & batalkan transaksi

#### **Task 2.4: Export Bulan ke Excel**

- Extend `ExcelExportService` untuk include transactions
- Sheet 1: Ringkasan (omzet, laba, pengeluaran)
- Sheet 2: Detail Order
- Sheet 3: Rekap Pengeluaran (group by description, sort by total)
- Sheet 4: Penarikan Owner
- **Demo:** Export Excel berhasil, data lengkap & akurat

---

### **FASE 3: Tutup Kas Harian & Rekonsiliasi (Core Business)**

**Prioritas: HIGH (pain point utama owner)**

#### **Task 3.1: Migration - Create `daily_cash_records` Table**

- Create migration file
- Schema dengan opening_cash, closing_cash_actual/expected, float_cash, is_finalized
- **Demo:** Table created, bisa insert dummy data

#### **Task 3.2: Daily Cash Model & Service**

- Create `lib/models/daily_cash_record.dart`
- Create `lib/services/daily_cash_service.dart`
- Methods: getCashRecord(date), createOrUpdate, finalize
- **Demo:** Bisa create/update daily cash record dari Dart

#### **Task 3.3: Report Harian - Modal Preview**

- Tombol "Report Harian" per tanggal di timeline
- Modal full-screen dengan sections: Ringkasan, Rekonsiliasi Kas, Saldo QRIS, Penjualan Top 5
- Kalkulasi laba pakai `DailyReport` class (dari business logic)
- **Demo:** Bisa lihat report harian, angka sesuai dengan sistem

#### **Task 3.4: Tutup Kas Harian - Form Input**

- Modal "Tutup Kas Harian" dari report harian
- Form input kas fisik aktual, float cash (editable)
- Real-time kalkulasi selisih & disetor ke owner
- Tombol "Finalisasi" → set `is_finalized = true`, locked
- **Demo:** Bisa tutup kas, data finalized tidak bisa diubah

#### **Task 3.5: Report Harian - Export PDF**

- Package `pdf` untuk generate PDF
- Layout sesuai contoh di brief PDF lo
- Tombol "Export PDF" di modal report harian
- **Demo:** PDF ter-generate, bisa dibuka di viewer

---

### **FASE 4: Tab Keuangan & Dashboard (Insight & Analytics)**

**Prioritas: MEDIUM (nice to have setelah core jalan)**

#### **Task 4.1: Keuangan Screen - Statistik Periode**

- Tab "Keuangan" di TabBar (screen yang sama dengan Transaksi)
- Date range picker (from - to)
- Kartu statistik: Omzet, Laba Kotor, Pengeluaran, Laba Bersih
- **Demo:** Bisa pilih periode custom, angka update real-time

#### **Task 4.2: Posisi Uang Real-time**

- Widget "Posisi Uang" dengan Cash on Hand & QRIS Balance
- Kalkulasi dari `FinancialPosition` class
- **Demo:** Angka posisi uang sesuai dengan sum transaksi all-time

#### **Task 4.3: Penjualan Per Produk (Top N)**

- Widget collapsible list produk terlaris (sort by qty atau revenue)
- Group by product_name dari order items
- **Demo:** Bisa lihat top 10 produk terlaris periode tertentu

#### **Task 4.4: Pengeluaran Terbesar**

- Widget collapsible list pengeluaran (sort by amount)
- Group by description, tampilkan frekuensi
- **Demo:** Bisa lihat pengeluaran terbesar & paling sering

#### **Task 4.5: Export Periode ke Excel/PDF**

- Extend export untuk periode custom (bukan hanya bulan)
- Include sheet Rekap Pengeluaran dengan ranking & persentase
- **Demo:** Export periode 29 Nov - 28 Des berhasil, data sesuai

---

### **FASE 5: Snapshot Kategori & Polish (Data Integrity)**

**Prioritas: LOW (enhancement, bisa nanti)**

#### **Task 5.1: Snapshot Category di Order Items**

- Modify `OrderService.createOrder()` → tambahkan `category_id` & `category_name` di items JSONB
- Migrate data lama: lookup category dari `products.category_id` (kalau ada)
- **Demo:** Order baru punya category di items, laporan tidak berubah kalau category diedit

#### **Task 5.2: Laporan Penjualan Per Kategori**

- Widget di report harian/bulanan: group penjualan by category_name
- **Demo:** Bisa lihat "Minuman: Rp 5jt, Makanan: Rp 3jt"

#### **Task 5.3: UI Polish & Error Handling**

- Loading states untuk semua query
- Error messages yang jelas (network error, validation error)
- Empty states (belum ada transaksi, belum ada order)
- **Demo:** App tidak crash, error message helpful

#### **Task 5.4: Timezone Settings (Optional)**

- UI untuk owner set timezone (kalau mau support multi-timezone nanti)
- Simpan di `profiles` atau `settings` table
- **Demo:** Owner bisa ganti timezone, laporan tetap akurat

---

## 7. RISK ASSESSMENT

### **A. Data Migration Risks**

| **Risk**                                    | **Severity** | **Mitigation**                                                                                                        |
| ------------------------------------------- | ------------ | --------------------------------------------------------------------------------------------------------------------- |
| **Data loss saat migrate expenses/incomes** | 🔴 HIGH      | Backup table dengan rename `_legacy`, bukan DROP. Jangan migrate kalau ada constraint error.                          |
| **Business date salah untuk data lama**     | 🟡 MEDIUM    | Pakai `created_at` as fallback untuk data sebelum fitur business_date. Test dengan sample data transaksi lintas hari. |
| **Kategori produk tidak ada di data lama**  | 🟡 MEDIUM    | Allow NULL untuk `category_name` di order items. Display "Tanpa Kategori" di laporan.                                 |
| **Float cash tidak konsisten**              | 🟢 LOW       | Default Rp 200k, bisa diubah owner. Validate opening_cash = float_cash hari kemarin saat create new record.           |

### **B. Performance Risks**

| **Risk**                                         | **Severity** | **Mitigation**                                                                                                            |
| ------------------------------------------------ | ------------ | ------------------------------------------------------------------------------------------------------------------------- |
| **Report harian lambat (> 5 detik)**             | 🟡 MEDIUM    | Create indexes: `business_date`, `payment_method`, `transaction_type`. Query pakai `WHERE business_date = ?` bukan range. |
| **Timeline berat kalau transaksi 1 bulan > 500** | 🟡 MEDIUM    | Pagination (infinite scroll), load 50 transaksi per page. Atau group by tanggal, expand per tanggal.                      |
| **Export Excel besar (> 10MB) gagal share**      | 🟢 LOW       | Limit periode max 3 bulan. Compress file sebelum share (ZIP).                                                             |

### **C. Business Logic Risks**

| **Risk**                                             | **Severity** | **Mitigation**                                                                                                                                                                                                                                 |
| ---------------------------------------------------- | ------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Cut-off jam 6 pagi tidak sesuai operasional real** | 🟡 MEDIUM    | Buat configurable di settings (fase 5). Untuk MVP pakai hardcode jam 6.                                                                                                                                                                        |
| **Penarikan owner salah dianggap pengeluaran**       | 🟡 MEDIUM    | Validasi UI: penarikan owner pakai warna/icon beda. Test case: owner withdrawal tidak mengurangi laba bersih.                                                                                                                                  |
| **Kas kembalian berubah, disetor salah**             | 🟢 LOW       | Locked setelah finalisasi. Owner harus edit float_cash sebelum finalize.                                                                                                                                                                       |
| **Timezone conversion error (UTC ↔ WIB)**            | 🟡 MEDIUM    | Simpan semua timestamp di DB sebagai UTC (`timestamptz`). Convert ke WIB hanya di business logic & display. Jangan pakai `DateTime.now()` tanpa konversi timezone. Test dengan mock timestamp di berbagai jam: 00:00, 05:59, 06:00, 23:59 WIB. |

### **D. Edge Cases**

| **Case**                                                    | **Handling**                                                                                                                                              |
| ----------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Order dibuat jam 05:50, completed jam 06:10**             | Pakai `business_date` dari `created_at`, bukan `completed_at`. Order masuk report hari kemarin.                                                           |
| **Owner finalisasi 2× di hari yang sama**                   | Cek `is_finalized = TRUE` sebelum allow finalize. Tampilkan error "Sudah finalized".                                                                      |
| **Kasir input pengeluaran dengan tanggal besok**            | Allow, tapi kasih warning "Tanggal di masa depan". Bisa untuk pre-record.                                                                                 |
| **Data transaksi dihapus (soft delete) setelah finalisasi** | Recalculate tidak otomatis. Owner harus "Re-finalize" (unfinalize → edit → finalize lagi). Atau lock delete untuk transaksi di hari yang sudah finalized. |

---

## 8. ACCEPTANCE CRITERIA

### **Test Cases (Harus Pass Semua)**

#### **TC-1: Business Date Cut-off**

```
GIVEN: Transaksi dibuat jam 02:00 WIB tanggal 16 Jan 2025
WHEN:  Order di-create
THEN:  business_date = 2025-01-15 (hari kemarin)
AND:   Muncul di report harian 15 Jan, bukan 16 Jan
```

#### **TC-2: Rekonsiliasi Kas Akurat**

```
GIVEN: Kas awal Rp 200k, penjualan cash Rp 1jt,
       pengeluaran cash Rp 150k
WHEN:  Lihat report harian
THEN:  Kas akhir expected = Rp 1.050k
AND:   Owner input kas aktual Rp 1.050k → selisih Rp 0
```

#### **TC-3: Penarikan Owner Tidak Kurangi Laba**

```
GIVEN: Laba bersih Rp 500k, penarikan owner Rp 200k
WHEN:  Lihat report harian
THEN:  Laba bersih tetap Rp 500k (tidak jadi Rp 300k)
AND:   Posisi uang berkurang Rp 200k
```

#### **TC-4: Snapshot Kategori**

```
GIVEN: Order dibuat dengan produk "Kopi" (kategori "Minuman")
WHEN:  Kategori produk diubah jadi "Hot Beverage"
THEN:  Order lama tetap tampil kategori "Minuman" di laporan
AND:   Order baru tampil kategori "Hot Beverage"
```

#### **TC-5: Soft Delete Transaksi**

```
GIVEN: Pengeluaran Rp 100k sudah disimpan
WHEN:  Owner batalkan dengan alasan "Salah input"
THEN:  Transaksi tetap muncul di timeline dengan label "Dibatalkan"
AND:   Total pengeluaran di report tidak include Rp 100k
```

#### **TC-6: Float Cash Dinamis**

```
GIVEN: Float cash default Rp 200k di hari 15 Jan
WHEN:  Owner ubah float cash jadi Rp 300k di hari 16 Jan
THEN:  Hari 15 Jan tetap Rp 200k (tidak berubah)
AND:   Hari 16 Jan opening cash = Rp 300k
```

#### **TC-7: Finalisasi Locked**

```
GIVEN: Tutup kas harian 15 Jan sudah di-finalisasi
WHEN:  Kasir coba edit kas fisik aktual
THEN:  Form tidak editable
AND:   Tampil pesan "Data sudah finalized, tidak bisa diubah"
```

#### **TC-8: Export Excel Lengkap & Akurat**

```
GIVEN: Periode 1-15 Jan 2025 ada:
       - 10 order (5 cash Rp 750k, 5 QRIS Rp 750k), total omzet Rp 1.500.000
       - 5 pengeluaran (3 cash Rp 300k, 2 QRIS Rp 200k), total Rp 500.000
       - 2 penarikan owner (1 cash Rp 200k, 1 QRIS Rp 100k), total Rp 300.000
WHEN:  Export ke Excel
THEN:  Sheet 1 (Ringkasan):
         Omzet = Rp 1.500.000 ✅
         Pengeluaran = Rp 500.000 ✅
         Penarikan Owner = Rp 300.000 (tidak masuk laba) ✅
AND:   Sheet 2 (Order): 10 baris, ada kolom payment_method ✅
AND:   Sheet 3 (Pengeluaran):
         5 baris, sorted by total amount DESC ✅
         Ada kolom "Jumlah Pembelian" & "% dari Total" ✅
         Baris TOTAL = Rp 500.000 ✅
AND:   Sheet 4 (Penarikan Owner): 2 baris, total Rp 300.000 ✅
AND:   File bisa dibuka di Google Sheets/Excel tanpa error ✅
```

---

## 9. SUCCESS METRICS

### **Phase 1 Success (Post-Launch 1 Bulan)**

- ✅ **Adoption Rate:** Owner finalisasi tutup kas harian ≥ 20 hari/bulan
- ✅ **Accuracy:** Selisih kas < Rp 50k di ≥ 80% hari
- ✅ **Efficiency:** Waktu input transaksi < 15 detik (target: 10 detik)
- ✅ **Report Usage:** Owner buka report harian ≥ 15× /bulan

### **Phase 2 Success (Post-Launch 3 Bulan)**

- ✅ **Decision Making:** Owner bisa jawab pertanyaan:
  - "Produk paling laris bulan ini?" (< 10 detik)
  - "Pengeluaran terbesar bulan ini?" (< 10 detik)
  - "Berapa uang yang bisa saya ambil?" (< 30 detik)
- ✅ **Data Integrity:** 0 complain tentang "angka laporan berubah-ubah"
- ✅ **Cashflow Visibility:** Owner tau posisi uang real-time (cash + QRIS)

---

## 10. OUT OF SCOPE (Fase MVP)

Fitur yang **TIDAK** diimplementasi di MVP, bisa jadi backlog nanti:

- ❌ **Tutup Buku Bulanan & Dana Owner** (dari brief PDF) → Terlalu kompleks untuk MVP, butuh input persediaan, penyusutan, kewajiban. Owner bisa hitung manual dulu dari report bulanan.
- ❌ **Multi-currency** → Semua rupiah (IDR).
- ❌ **Multi-cafe/branch** → Single location (KARA COFFEE Karawang).
- ❌ **Inventory tracking** → Tidak track stok bahan baku real-time.
- ❌ **Supplier management** → Pengeluaran pakai free-text description, tidak link ke supplier.
- ❌ **Employee management** → Kasir input transaksi, tapi tidak ada payroll atau attendance.
- ❌ **Tax calculation (pajak)** → Laba bersih sebelum pajak, owner hitung pajak manual.
- ❌ **Forecast/budgeting** → Tidak ada fitur "bulan depan target omzet X".
- ❌ **Notification/reminder** → Tidak ada push notif "Tutup kas belum finalized".
- ❌ **Mobile Web (PWA)** → MVP fokus ke native mobile app (Android/iOS). Web responsive bisa jadi phase 2 kalau owner butuh akses dari browser.

---

## ✅ SUMMARY

**Rencana ini sudah aligned dengan brief PDF + hasil diskusi:**

- ✅ Transaksi terpusat (order, pengeluaran, pemasukan, penarikan owner)
- ✅ Tutup kas harian dengan rekonsiliasi & float cash
- ✅ Report harian (PDF) & bulanan (Excel)
- ✅ Posisi uang real-time (Cash + QRIS)
- ✅ Business date dengan cut-off jam 6 pagi
- ✅ Soft delete untuk integritas data
- ✅ Role-based access (kasir vs admin)
- ✅ Snapshot kategori produk (tidak terpengaruh perubahan)
- ✅ **Navigation:** Bottom nav (Transaksi/Pengaturan) + Top TabBar (Transaksi/Keuangan)

**4 Fase Implementasi (prioritized):**

1. **Fase 1:** Foundation (timezone, migration, business date)
2. **Fase 2:** Timeline & Input Cepat (UI core)
3. **Fase 3:** Tutup Kas & Report Harian (core business)
4. **Fase 4:** Tab Keuangan & Dashboard (analytics)

**Estimasi Kompleksitas:**

- Fase 1-2: **2-3 minggu** (foundational, banyak migration)
- Fase 3: **2 minggu** (business logic kompleks)
- Fase 4: **1-2 minggu** (mostly UI + aggregation)
- **Total: 5-7 minggu** untuk MVP lengkap
