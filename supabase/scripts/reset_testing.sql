-- KHUSUS PROJECT TESTING. Semua tanggal dan semua pengguna, termasuk transaksi batal.
-- Jalankan SELURUH file di SQL Editor sebagai postgres. Ubah hanya mode di baris terakhir.
-- PREVIEW tidak mengubah data. Untuk langkah berikutnya baca supabase/README.md.
-- Fungsi sementara hanya tersedia di sesi SQL ini, tidak menjadi RPC aplikasi.
create or replace function pg_temp.kara_reset_testing(p_mode text)
returns table (
  mode text, request_id bigint, foto_nota bigint, metadata_nota bigint,
  pesanan bigint, transaksi bigint, verifikasi bigint, mutasi_kas bigint,
  tutup_kas bigint, initialized boolean
)
language plpgsql security invoker set search_path = '' set lock_timeout = '5s' as $$
declare
  project_url text;
  cron_token text;
  job_request bigint;
begin
  if p_mode is null or p_mode not in ('PREVIEW', 'HAPUS_FOTO_TESTING', 'RESET_OPERASIONAL_TESTING') then
    raise exception 'Mode tidak dikenal. Gunakan PREVIEW untuk melihat data.';
  end if;

  if p_mode <> 'PREVIEW' then
    -- Kunci yang juga digunakan RPC kas dan checkout. Jangan menunggu kasir aktif.
    if not pg_try_advisory_xact_lock(61224, 1) then
      raise exception 'Kas sedang digunakan. Tutup aplikasi di semua perangkat lalu coba lagi.';
    end if;
    lock table public.expense_receipts in share row exclusive mode;
  end if;

  if p_mode = 'HAPUS_FOTO_TESTING' then
    -- Jangan hapus berkas yang tidak cocok dengan metadata nota aplikasi.
    if exists (
      select from storage.objects o where o.bucket_id = 'expense-receipts'
        and not exists (select from public.expense_receipts r
          where r.path = o.name and r.removed_at is null)
    ) or exists (
      select from public.expense_receipts r
      where r.removed_at is null and r.path <> r.transaction_id::text || '.jpg'
    ) then
      raise exception 'Ada file atau path nota yang tidak dikenali. Periksa bucket expense-receipts.';
    end if;

    if exists (select from storage.objects where bucket_id = 'expense-receipts') then
      select decrypted_secret into project_url from vault.decrypted_secrets where name = 'kara_project_url';
      select decrypted_secret into cron_token from vault.decrypted_secrets where name = 'kara_receipt_cron_token';
      if nullif(trim(project_url), '') is null or nullif(trim(cron_token), '') is null then
        raise exception 'Periksa kara_project_url dan kara_receipt_cron_token di Vault.';
      end if;
      -- Gunakan jalur Storage API yang sama dengan Cron. HTTP baru dikirim setelah commit.
      update public.expense_receipts set expires_at = least(expires_at, now()) where removed_at is null;
      select net.http_post(
        url := rtrim(project_url, '/') || '/functions/v1/cleanup-receipts',
        headers := jsonb_build_object('Content-Type','application/json','Authorization','Bearer ' || cron_token),
        body := '{}'::jsonb, timeout_milliseconds := 60000
      ) into job_request;
    end if;
  elsif p_mode = 'RESET_OPERASIONAL_TESTING' then
    if exists (select from storage.objects where bucket_id = 'expense-receipts') then
      raise exception 'Foto nota masih ada. Selesaikan HAPUS_FOTO_TESTING lalu cek PREVIEW terlebih dahulu.';
    end if;
    -- Satu operasi atomik. RESTRICT menolak FK tambahan di luar daftar ini.
    truncate table
      public.cash_reviews, public.expense_receipts, public.transactions,
      public.cash_transfers, public.daily_cash_records, public.orders, public.cash_settings
      restrict;
  end if;

  return query select p_mode, job_request,
    (select count(*) from storage.objects where bucket_id = 'expense-receipts'),
    (select count(*) from public.expense_receipts),
    (select count(*) from public.orders),
    (select count(*) from public.transactions),
    (select count(*) from public.cash_reviews),
    (select count(*) from public.cash_transfers),
    (select count(*) from public.daily_cash_records),
    exists(select from public.cash_settings);
end $$;

select * from pg_temp.kara_reset_testing('PREVIEW');
