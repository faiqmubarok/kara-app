# Kara Coffee — Point of Sale App

Aplikasi kasir (POS) untuk Kara Coffee, dibangun dengan Flutter dan Supabase.

## Fitur

- Autentikasi kasir dengan Supabase Auth
- Manajemen menu dan kategori produk
- Keranjang belanja dan proses pembayaran
- Ekspor laporan harian dan bulanan ke PDF
- Berbagi laporan via share sheet
- Upload foto produk menggunakan kamera atau galeri

## Tech Stack

- **Flutter** — UI framework
- **Supabase** — Backend (database, auth, storage)
- **pdf** — Laporan harian dan bulanan
- **share_plus** — Berbagi file/laporan
- **image_picker** — Upload foto produk

## Memulai

### Prasyarat

- Flutter SDK `^3.14.0`
- Akun dan project Supabase

### Setup

1. Clone repository ini.
2. Salin [contoh konfigurasi](lib/config/supabase_config.example.dart) ke
   `lib/config/supabase_config.dart`. Isi `anonKey` dengan **Publishable key**
   (`sb_publishable_…`) dari **Settings → API Keys** di project yang sama.

   ```dart
   class SupabaseConfig {
     static const String url = 'YOUR_SUPABASE_URL';
     static const String anonKey = 'sb_publishable_...';
   }
   ```

3. Install dependencies:

   ```bash
   flutter pub get
   ```

4. Jalankan aplikasi:

   ```bash
   flutter run -d chrome
   ```

### Login username

Aplikasi memakai username dan password secara bawaan. Untuk setup Supabase
atau rollback ke login email, ikuti [panduan Supabase dan Flutter](supabase/README.md).

## Struktur Direktori

```
lib/
├── config/         # Konfigurasi Supabase
├── providers/      # State management (cart, session)
├── screens/        # Halaman-halaman utama
│   ├── cart/
│   ├── categories/
│   └── payment/
├── theme/          # App theme
└── widgets/        # Widget reusable (auth guard, dll)
```
