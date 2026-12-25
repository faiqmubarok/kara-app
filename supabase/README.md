# Supabase Kara Coffee

## Mutasi bulanan dan laporan laba

**Jika tiga migrasi 24 Desember sudah dijalankan**, siapkan cadangan dan
hentikan sementara input di semua perangkat, lalu:

1. Jika belum pernah, jalankan [20261225_cash_movements.sql](migrations/20261225_cash_movements.sql).
   Untuk mengecek, jalankan `select to_regprocedure('public.transfer_cash(uuid,text,text,numeric,numeric,text)');`
   di SQL Editor. Jika hasilnya bukan `null`, lewati langkah ini.
2. Jalankan [20261226_monthly_finance.sql](migrations/20261226_monthly_finance.sql) **sekali**.
   Tidak perlu reset, memasukkan saldo awal, mengubah Vault atau menjadwalkan ulang Cron.
3. Jalankan [verify_cash_accounts.sql](scripts/verify_cash_accounts.sql) sebagai
   `postgres`. Hasilnya satu baris dengan 11 kolom bernilai `true`.
4. Pasang aplikasi baru di perangkat admin dan kasir. Buka **Keuangan →
   Posisi Uang Saat Ini → Lihat Mutasi Kas**. Riwayat mengikuti bulan laporan,
   saldo saat ini mengikuti hari bisnis terbaru. Filter **Semua** memuat seluruh
   kantong termasuk riwayat Bank. Transfer terlihat sekali dan tidak menambah
   total masuk atau keluar kecuali biayanya. Pilih kantong untuk melihat satu sisi.

**Jika baru dari rilis 17 Desember**, jalankan berurutan [kantong kas](migrations/20261224_cash_accounts.sql),
[nota](migrations/20261224_expense_receipts.sql), dan [akses POS dan HPP](migrations/20261224_pos_access.sql)
sebelum langkah 1. Pastikan `products` memakai UUID, `variant_groups` dan `add_ons`
JSONB. Siapkan pembersihan nota satu kali sesuai panduan di bawah.

### Perhitungan saldo setelah upgrade

- Semua penjualan selesai masuk Kas Kasir untuk tunai atau Kas GoPay untuk QRIS.
  Transaksi lama tanpa kantong mengikuti metode yang sama. Transaksi dengan
  kantong eksplisit dan saldo Bank lama tetap mengikuti sumber aslinya.
- Pengaturan awal, penyesuaian `opening` dan `variance`, hasil tutup kas, serta
  transfer yang belum dikonfirmasi tetap di database sebagai arsip. Semuanya
  dikecualikan dari mutasi, saldo dan laporan. Transfer terkonfirmasi tetap dihitung.
- Saldo dihitung dari seluruh riwayat. Jika uang nyata hanya pernah dimasukkan
  lewat pengaturan awal dan tidak ada di riwayat, catat **hanya** tambahan modal
  yang benar lewat Pemasukan. Jangan catat ulang omzet atau modal yang sudah ada.
  Jika pernah ada serah terima nyata yang belum tercatat, cek dahulu sebelum
  mencatat perpindahan. Saldo historis dapat negatif; pengeluaran dan transfer
  baru memerlukan saldo sumber yang cukup termasuk biaya.

### Pembersihan nota

- Simpan token acak panjang khusus job di Edge Functions → Secrets sebagai
  `RECEIPT_CRON_TOKEN`. Di Vault buat `kara_receipt_cron_token` berisi token
  yang sama dan `kara_project_url` berisi URL proyek tanpa garis miring akhir.
  Jangan simpan token atau service role di Flutter, SQL dalam repo, atau log.
- Deploy `supabase functions deploy cleanup-receipts --project-ref <project-ref>`.
  `verify_jwt=false` khusus fungsi ini karena handler memeriksa token Cron.
  Jalankan [jadwal](scripts/schedule_receipt_cleanup.sql) di SQL Editor.
- Setiap jam pada menit 00, job menghapus via Storage API foto yang jatuh tempo
  dalam satu jam ke depan atau sudah lewat 90 × 24 jam sejak unggah, termasuk
  yang belum diverifikasi. Jika layanan gagal, job berikutnya mengulang.
  Cek `cron.job_run_details`, respons HTTP `net._http_response`, log fungsi,
  dan `expense_receipts.last_error`. `removed_at` hanya diisi setelah sukses.
  Transaksi tetap ada. Periksa sisa kuota Storage di Dashboard → Usage.
- Uji staging: unggah foto via kasir; pastikan admin dapat membuka dan akun
  lain tidak bisa. Pada **nota dummy** majukan jatuh tempo ke 30 menit dari
  sekarang lalu jalankan job staging; periksa berkas hilang, transaksi utuh,
  dan pemanggilan ulang tidak menghapus berkas lain.

### Alur operasional

- Kasir membuka **Pesanan → Mutasi Kas** untuk melihat saldo saat ini, total
  masuk/keluar dan saldo akhir bulan pilihan. **Catat Belanja**
  langsung memotong Kas Kasir. Tekan belanja sendiri untuk melihat status dan nota.
- **Mutasi Kas** menampilkan perubahan saldo per hari bisnis. Buka tanggal
  untuk melihat saldo awal dan akhir, jumlah pesanan selesai dan total penjualan
  per metode, serta mutasi lain satu per satu beserta jamnya. Kasir hanya melihat
  Kas Kasir. Di filter **Semua**, pindah kas tampil sekali tanpa mengubah total.
- Admin membuka **Transaksi → + → Pindah Kas**. Pilih dua kantong berbeda di antara Kas Kasir, Kas Tunai,
  dan Kas GoPay. Keenam arah langsung tercatat tanpa penerima atau persetujuan.
  Pindah kas tidak mengirim dana eksternal. Biaya admin mengurangi kantong sumber
  sebagai satu pengeluaran. Identitas pencatat mengikuti akun login admin.
- Admin meninjau nota dan memverifikasi belanja dari detail pengeluaran di
  **Transaksi**. Verifikasi tanpa perubahan nominal tidak memotong saldo lagi.
  Kedua owner berbagi Kas Tunai, dengan penarikan pribadi direkap per akun admin.
- **Cek Kas** di laporan kasir hanya untuk membandingkan uang fisik dengan saldo.
  Tidak ada penutupan harian. Hari bisnis baru dimulai pukul 06.00 WIB.

### Statistik dan PDF admin

- Omzet = penjualan selesai setelah diskon. Laba kotor = omzet − HPP terjual.
  Laba bersih = laba kotor + pendapatan lain − beban operasional − pajak tercatat.
  Biaya admin termasuk beban operasional. Bahan Baku mengurangi kas, tetapi tidak
  dibebankan lagi di luar HPP. Pembelian Aset tidak langsung dibebankan;
  aplikasi tidak menghitung penyusutan otomatis. Modal dan penarikan pribadi
  bukan keuntungan atau beban.
- Pilih kategori saat input admin atau saat verifikasi pengeluaran kasir.
  Untuk data lama, buka detail **Verifikasi belanja** atau **Pilih kategori**
  untuk pemasukan. Kategori tidak ditebak dari deskripsi. Jika kategori belum
  dikenali, pengeluaran sementara dibebankan dan pemasukan dikecualikan dari laba.
  Laba ditandai estimasi sampai kategorinya lengkap atau jika ada HPP kosong/nol.
- **Performa Mingguan** mengikuti tanggal bisnis 1–7, 8–14, dan seterusnya
  hingga akhir periode. Arus kas masuk meliputi penjualan dan seluruh pemasukan;
  keluar mencakup semua pengeluaran serta penarikan owner. Perpindahan internal
  tidak mengubah arus kas usaha. Ekspor harian dan bulanan memakai PDF.

Untuk pengujian lokal, gunakan `psql -X -d <database-uji-kosong> -f supabase/scripts/test_cash_fixture.sql`.
Fixture membuat skema Auth/Storage simulasi, menguji versi lama, menerapkan
koreksi dan menjalankan `test_cash_movements.sql`. Jangan jalankan fixture di Supabase.

## Reset data testing sebelum serah terima

Gunakan [reset_testing.sql](scripts/reset_testing.sql) **hanya jika seluruh data
operasional masih simulasi**. Script tidak membedakan transaksi asli dan dummy.
Sebelum menghapus, pastikan proyek benar, simpan backup yang dibutuhkan, dan
tutup aplikasi di semua perangkat. Penghapusan foto terpisah dari reset database
dan tidak dapat dibatalkan dengan rollback SQL.

Di **SQL Editor** sebagai `postgres`, jalankan **seluruh file** setiap kali.
Ubah hanya teks `PREVIEW` di **baris terakhir**, di salinan SQL Editor.

1. `PREVIEW` — periksa jumlah data. Jika `foto_nota = 0`, langsung ke langkah 3.
2. `HAPUS_FOTO_TESTING` — semua foto nota ditandai kedaluwarsa, termasuk yang
   belum diverifikasi. Script memanggil `cleanup-receipts` melalui Vault dan
   `pg_net` seperti Cron. Hasil pertama berisi `request_id`; penghapusan
   berjalan setelah query selesai. Tunggu beberapa detik, jalankan lagi dalam
   mode `PREVIEW`. Jika masih tersisa, cek `net._http_response` untuk ID itu
   dan log fungsi. Maksimal 500 foto per panggilan; ulangi langkah ini bila
   masih ada batch berikutnya. Cron tetap mencoba nota yang gagal.
3. `RESET_OPERASIONAL_TESTING` — hanya setelah `foto_nota = 0`. Mengosongkan
   pesanan, transaksi, verifikasi, metadata nota, transfer, selisih, riwayat
   tutup kas dan konfigurasi saldo awal/minimal kas. Semua hitungan harus
   `0` dan `initialized` harus `false`. Kembalikan mode ke `PREVIEW`.
4. Buka ulang aplikasi. Ketiga kantong langsung aktif mulai dari nol.

Akun, profil, produk, kategori, promo (termasuk `usage_count`), gambar produk,
avatar, definisi kantong, arsip `*_legacy`, bucket, Vault dan Cron tetap ada.
Tidak perlu migrasi ulang atau deploy ulang Edge Function.

## Foto profil — unggahan ditolak (403)

Untuk aplikasi yang mengunggah `<uuid>.<versi>.jpg` atau `.png`, jalankan
[20261219_avatar_storage.sql](migrations/20261219_avatar_storage.sql) **sekali**
di SQL Editor proyek yang dipakai aplikasi. Policy baru hanya berlaku di
bucket `avatars`, tanpa menonaktifkan RLS atau mengubah policy lama.
Unggahan memakai `INSERT`; pembersihan foto lama memakai `SELECT` dan `DELETE`.

Jalankan [verify_avatar_storage.sql](scripts/verify_avatar_storage.sql).
Semua kolom boolean seharusnya `true`. Jika `restrictive_insert_policies`
berisi nama policy, periksa syaratnya di Storage → Policies: policy `RESTRICTIVE`
tetap harus dipenuhi. Aplikasi memakai URL publik untuk menampilkan foto.
Uji mengganti foto dua kali berturut-turut dengan akun yang sama.

## Laporan dan saldo usaha

Laporan admin menggunakan skema operasional kasir yang ada, tanpa migrasi
keuangan tambahan. Batas hari bisnis adalah pukul 06.00 WIB.

- **Modal awal**: bila perlu, catat melalui Transaksi → Pemasukan sekali untuk
  masing-masing kantong. Catat hanya uang yang
  belum tercakup dalam riwayat. Tombol isi cepat hanya mengisi deskripsi.
- **Saldo akhir** = saldo sebelumnya + penjualan selesai setelah diskon +
  pemasukan − pengeluaran − penarikan pribadi. Saldo dihitung per metode,
  termasuk transfer neto per metode. Pembatalan tidak dihitung. Saldo akhir
  hari atau bulan sebelumnya tetap dibawa melewati periode kosong.
- **Laba kotor** = omzet setelah diskon − HPP produk terjual. HPP tidak
  mengurangi saldo lagi. Uang laci yang diserahkan ke owner tetap uang usaha;
  hanya biaya transfer yang mengurangi total saldo usaha.
- **Posisi Uang Saat Ini** di aplikasi selalu sampai hari bisnis ini. Saldo di
  laporan bulanan hanya sampai akhir periode terpilih, termasuk saat melihat bulan lama.
- **Ekspor admin**: pilih bulan di Transaksi atau Keuangan. Di Keuangan tekan
  tombol unduh untuk bulan terpilih (sampai hari bisnis ini untuk bulan
  berjalan). Untuk laporan harian, buka Transaksi → Laporan → Ekspor PDF.
  Chrome mengunduh berkas `.pdf`; perangkat seluler membuka menu berbagi.
- **PDF harian** memisahkan perubahan saldo usaha dari kas laci. Mutasi Kas
  Kasir mencakup saldo sebelumnya, penjualan tunai dan arus kas lainnya.
  **PDF bulanan** merangkum penjualan per minggu, produk, pengeluaran berdasarkan
  deskripsi, saldo tercatat per metode dan posisi per kantong. Saldo QRIS
  belum mencerminkan status pencairan. Pengeluaran bisa termasuk pembelian stok
  dan peralatan sehingga tidak otomatis dianggap biaya operasional.
- Untuk memeriksa tata letak dengan data simulasi, jalankan
  `flutter test --dart-define=KARA_PDF_PREVIEW=true test/pdf_report_test.dart`.
  Contoh laporan tersedia di `build/reports/`.

## Arsip rilis operasional kasir 1.0.1+2 (sebelum 24 Desember)

Untuk proyek yang sudah memakai login username, `transactions`, `orders.business_date`
dan `daily_cash_records`. Pastikan `login-username` sudah aktif dan kedua akun
bisa masuk. Bila belum, ikuti bagian login di bawah terlebih dahulu.

1. Siapkan cadangan dan APK baru. Jadwalkan di luar jam jualan karena aplikasi
   lama menulis kas langsung ke tabel. Selesaikan pesanan yang masih diproses.
2. Di SQL Editor sebagai `postgres`, jalankan **sekali**
   [20261217_cashier_operations.sql](migrations/20261217_cashier_operations.sql)
   secara utuh. Jangan jalankan ulang migrasi historis. Jika ada error, hentikan
   rilis dan periksa pesan pertama. Migrasi berjalan dalam satu transaksi.
3. Jalankan [verify_cashier_operations.sql](scripts/verify_cashier_operations.sql)
   dan pastikan semua kolom `true`. Pasang APK baru di semua perangkat.
4. Uji login kasir dan owner dengan USB terlepas, memakai Wi-Fi dan data seluler.
   Coba buka ulang aplikasi, lalu periksa pemulihan ketika koneksi kembali.
   Di **Pesanan → Laporan**, cek kesesuaian total tunai dan QRIS dengan laporan
   admin pada tanggal yang sama. Filter status pesanan tidak memfilter laporan.
   Input **Cek Kas** tidak disimpan. Cek badge di katalog setelah pesanan selesai.
5. Finalisasi hanya saat benar-benar tutup toko. Kas awal pertama Rp100.000;
   selanjutnya dari kembalian finalisasi terakhir, termasuk sesudah hari libur.
   Bila ada hari yang terlewat, periksa dan tutup berurutan. Perubahan kas awal
   maupun penjualan saat form terbuka bisa mengharuskan pemuatan ulang.
   Sesudah ditutup, pesanan untuk hari itu terkunci sampai hari bisnis baru
   (06.00 WIB). Pengeluaran owner tidak memotong laci. Laporan lama yang sudah
   ditutup mempertahankan nominal rekonsiliasi saat finalisasi.

Rilis ini membatasi transaksi keuangan dan catatan kas resmi. Checkout masih
memakai HPP pada data produk dan item pesanan. RPC laporan kasir tidak memuat HPP.

**Build Android:** `flutter build apk --release`. Jika `android/key.properties`
tersedia, Gradle memakai `storeFile` (absolut atau relatif ke `android/`),
`storePassword`, `keyAlias`, dan `keyPassword`. Simpan keystore dan kata sandi
di luar Git. Tanpa konfigurasi itu, APK lokal memakai tanda tangan debug.
Update di atas instalasi lama memerlukan sertifikat yang sama.

## Login username Kara Coffee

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
