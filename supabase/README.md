# Login username Kara Coffee

Urutan rilis: **Dashboard → profil → Edge Function → Flutter**. Jalankan file
SQL yang disebut di bawah secara utuh, satu per satu, sebagai `postgres` di
SQL Editor. Ini perubahan untuk project yang sudah berjalan, bukan inisialisasi
database kosong. Jangan jalankan ulang seluruh folder `migrations/`.

## Fase 1 — Dashboard dan profil

1. Pastikan project benar dan tersedia cadangan. Pada **Authentication**,
   matikan **Allow new users to sign up** lalu simpan. Pertahankan **Email**
   aktif dan **Confirm email** ON. `config.toml` lokal tidak mengubah Dashboard.
2. Jalankan [add_profile_username.sql](migrations/add_profile_username.sql)
   **sekali**. Perubahan berada dalam satu transaksi. Jika gagal, periksa error
   pertama sebelum melanjutkan.
3. Jalankan [verify_profile_username.sql](scripts/verify_profile_username.sql).
   Hasil hanya berupa jumlah dan status:

   | Kolom | Sebelum penetapan | Sesudah penetapan |
   |---|---:|---:|
   | `total_auth_users`, `total_profiles` | 2, 2 | 2, 2 |
   | `total_admin`, `total_cashier` | 1, 1 | 1, 1 |
   | `unmatched`, `without_email`, `unconfirmed_email` | 0, 0, 0 | 0, 0, 0 |
   | `without_username` | 2 | 0 |
   | `rls_enabled`, `username_guard_enabled`, `client_writes_blocked` | semuanya `true` | semuanya `true` |

   Angka ini untuk dua akun yang diaudit. Bila hasil berbeda, periksa akun,
   konfirmasi email dan hak akses sebelum rilis. Coba login email versi lama.
4. Cocokkan **UUID** di **Authentication → Users** dengan `id` pada
   **Table Editor → public.profiles**. Pilih username untuk setiap akun.
   **Periksa ejaan dan pemilik sebelum menyimpan: sekali tersimpan, username
   tidak bisa diganti atau dikosongkan, termasuk oleh admin.**
   Gunakan 3–24 karakter ASCII, diawali huruf, selanjutnya huruf, angka, atau
   `_`. Kapital tersimpan sebagai huruf kecil. Spasi, email, dan duplikat ditolak.
5. Isi **hanya** kolom `username` pada baris tersebut. Bila Table Editor tidak
   berjalan sebagai `postgres`, gunakan SQL Editor sebagai `postgres`. Ganti
   kedua placeholder untuk **satu** akun setiap kali:

   ```sql
   UPDATE public.profiles
   SET username = '<username_final>'
   WHERE id = '<uuid_dari_authentication_users>'::uuid
     AND username IS NULL
   RETURNING role, username;
   ```

   Pastikan tepat satu baris dikembalikan. Jangan simpan pemetaan akun di Git.
   Setelah kedua akun selesai, ulangi langkah 3 dan beri tahu username ke
   masing-masing pengguna.

### Akun berikutnya

Buat akun di **Authentication → Users → Add user** seperti biasa. Pastikan
email terkonfirmasi. Profil terbentuk otomatis sebagai `cashier` dengan
`username = NULL`. Tetapkan username seperti pada langkah 4–5. Bila perlu,
ubah `role` ke `admin` secara terpisah lewat Dashboard. Role `admin` aplikasi
tidak memberikan hak administrator database.

### Skema dan trigger

Sebelum migrasi, `public.profiles.id` adalah PK UUID yang mereferensikan
`auth.users.id ON DELETE CASCADE`. Kolom lainnya: `role text NOT NULL`
(`admin` atau `cashier`, default `cashier`) dan `created_at timestamptz`
(default `now()`). Trigger `on_auth_user_created` memanggil
`public.handle_new_user()` sesudah `INSERT` pada `auth.users`. Fungsi lama
membaca role dari `raw_user_meta_data`. Versi baru menetapkan `cashier` tanpa
membaca metadata. Akun dan role lama tidak ditulis ulang.

`username` sengaja nullable agar profil bisa dibuat sebelum owner memilih
username. Trigger memeriksa role database saat penetapan pertama, menormalisasi
huruf, lalu mengunci pasangan UUID dan username. PostgreSQL memeriksa format
dan keunikan. Policy RLS baca/ubah profil sendiri tetap berlaku. Hak
`INSERT`/`UPDATE` klien dibatasi ke kolom lama; `TRUNCATE` dan `TRIGGER`
dicabut dari klien. Nama, HP, dan avatar tetap melalui metadata Auth.

## Fase 2 — Login server

1. Setelah Fase 1 terverifikasi, jalankan
   [prepare_username_login.sql](migrations/prepare_username_login.sql) sekali.
   Biarkan skema `kara_auth` di luar daftar **Exposed schemas**. Periksa
   akses RPC dengan query berikut. Hanya `service_role` boleh bernilai `true`:

   ```sql
   SELECT db_role, has_function_privilege(
     db_role, 'public.prepare_username_login(text,text)', 'EXECUTE'
   ) AS can_prepare_login
   FROM (VALUES ('anon'), ('authenticated'), ('service_role')) AS roles(db_role);
   ```

2. Deploy **hanya** `login-username` dari root repository setelah verifikasi.
   Dengan Supabase CLI yang sudah login:

   ```sh
   supabase functions deploy login-username --project-ref <project-ref>
   ```

   Atau di Dashboard, buat Edge Function `login-username`, tambahkan
   [index.ts](functions/login-username/index.ts) dan [login.ts](functions/login-username/login.ts)
   dalam folder yang sama. Matikan **Verify JWT** khusus fungsi ini karena
   pengguna belum login. Ini juga diatur di `config.toml` untuk CLI.
3. Function memakai `SUPABASE_URL`, public key dan secret key bawaan platform.
   Di `lib/config/supabase_config.dart`, isi `anonKey` dengan **Publishable key**
   (`sb_publishable_…`) dari **Settings → API Keys** project yang sama.
   Jalankan ulang Flutter setelah mengganti key. Respons `401 unauthorized`
   berarti function menolak kunci aplikasi sebelum memeriksa kredensial login.
   Jangan memasukkan password, token atau key server ke log.

Endpoint memeriksa public key project, menerima JSON maksimal 4 KiB dan
memanggil RPC khusus server yang hanya mengembalikan izin percobaan dan UUID.
Kuota bersama antar-instance: 30 percobaan per sumber dan 8 per username
per 5 menit, termasuk login sukses dan username tak dikenal. Sumber memakai
`cf-connecting-ip` dari gateway hosted; bila tidak tersedia, kuota sumber
dipakai bersama. Bucket kedaluwarsa dibersihkan saat permintaan berikutnya.
Rate limit Auth juga berlaku dan bisa terbagi antar pengguna Edge Function.

Email diambil melalui Auth Admin API di server. Supabase Auth memeriksa
password dan UUID hasil login harus cocok. Hanya pasangan token sesi yang
diteruskan ke SDK Flutter. Kesalahan kredensial memakai pesan generik.

## Fase 3 — Uji login username

```sh
flutter run -d chrome
```

`flutter run` dan `flutter build` memakai username secara bawaan.
Aplikasi tidak mencoba email jika login username gagal.
Provider email Supabase tetap aktif untuk kompatibilitas akun, verifikasi
password, dan rollback. Username kosong menghalangi login **username** saja;
ini bukan cara menonaktifkan akun. Reset password tetap melalui manajer.

Sebelum membagikan build, uji kedua role: login dengan variasi kapital, password
salah, restart, refresh sesi, logout, hak akses tab, perubahan nama/HP/avatar,
username read-only, dan transaksi lama. Uji akun baru serta perubahan password
di lingkungan uji. Pastikan sesi versi lama tetap bisa dipulihkan.

## Rollback

- **Sesudah username diisi atau Fase 2 dimulai:** gunakan build email sebelumnya
  atau tambahkan `--dart-define=KARA_USERNAME_LOGIN=false` saat menjalankan atau
  membangun aplikasi. Pertahankan username, UUID, email, dan password.
  Nonaktifkan fungsi baru hanya setelah semua perangkat kembali ke login email.
- **Hanya jika seluruh username masih kosong dan sebelum Fase 2:** bila
  perlu membatalkan penambahan kolom, gunakan
  [rollback_profile_username.sql](scripts/rollback_profile_username.sql).
  Script menolak jika sudah ada username atau RPC Fase 2. Signup publik tetap
  OFF, role awal tetap `cashier`, dan hak `TRUNCATE`/`TRIGGER` tetap dibatasi.

## Pengujian lokal

```sh
flutter test --no-pub
flutter test --no-pub --dart-define=KARA_USERNAME_LOGIN=false
deno test supabase/functions/login-username
```

Tes Flutter dan Deno memakai respons HTTP simulasi. Uji Dashboard dan perangkat
tetap diperlukan untuk memverifikasi konfigurasi project yang dituju.
