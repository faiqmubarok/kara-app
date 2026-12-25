-- Jalankan setelah mengisi Vault dan deploy cleanup-receipts.
create extension if not exists pg_cron;
create extension if not exists pg_net;
select cron.schedule('kara-cleanup-receipts','0 * * * *',$job$
  select net.http_post(
    url:=(select decrypted_secret from vault.decrypted_secrets where name='kara_project_url') || '/functions/v1/cleanup-receipts',
    headers:=jsonb_build_object('Content-Type','application/json','Authorization','Bearer ' ||
      (select decrypted_secret from vault.decrypted_secrets where name='kara_receipt_cron_token')),
    body:='{}'::jsonb, timeout_milliseconds:=60000
  );
$job$);
