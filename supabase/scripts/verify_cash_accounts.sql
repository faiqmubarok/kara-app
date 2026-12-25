-- Hanya baca. Jalankan sebagai postgres setelah migrasi dan penjadwalan.
select
  (select count(*)=3 from public.cash_accounts where active) as accounts_ok,
  (select bool_and(relrowsecurity) from pg_class where oid in
    ('public.cash_accounts'::regclass,'public.cash_settings'::regclass,'public.cash_transfers'::regclass,
     'public.transactions'::regclass,'public.cash_reviews'::regclass,'public.expense_receipts'::regclass)) as rls_ok,
  (select bool_and(not has_table_privilege('authenticated',r,'INSERT,UPDATE,DELETE'))
    from unnest(array['public.transactions','public.cash_transfers','public.daily_cash_records',
      'public.cash_settings','public.cash_accounts','public.expense_receipts','public.cash_reviews']) as r) as writes_rpc_only,
  not has_schema_privilege('authenticated','kara_cash','USAGE') as internal_hidden,
  has_table_privilege('authenticated','public.pos_orders','SELECT') and
    has_table_privilege('authenticated','public.pos_products','SELECT') and
    not has_table_privilege('authenticated','public.orders','INSERT') and
    not has_column_privilege('authenticated','public.orders','status','UPDATE') as pos_ok,
  (select count(*)=7 and bool_and(has_function_privilege('authenticated',oid,'EXECUTE')
      and not has_function_privilege('anon',oid,'EXECUTE')) from pg_proc
    where pronamespace='public'::regnamespace and proname in
    ('cash_balances','post_cash_transaction','review_cash_transaction',
     'transfer_cash','get_cashier_daily_summary','cash_movements','monthly_cash_movements')) as rpc_ok,
  to_regprocedure('public.post_cash_transaction(uuid,text,text,numeric,text,date,text)') is not null
    and not has_function_privilege('authenticated',
      to_regprocedure('kara_cash.review_cash_transaction(uuid,text,text,text,text,numeric,timestamptz)'),
      'EXECUTE') as categories_ok,
  not exists(select from pg_proc where pronamespace='public'::regnamespace
    and proname in ('configure_cash','request_cash_transfer','resolve_cash_transfer','finalize_daily_cash','cash_dashboard')
    and (has_function_privilege('authenticated',oid,'EXECUTE')
      or has_function_privilege('anon',oid,'EXECUTE'))) as old_flow_disabled,
  exists(select from storage.buckets where id='expense-receipts' and not public and file_size_limit=200000) as private_bucket,
  (select count(*)=2 from pg_policies where schemaname='storage' and tablename='objects'
    and policyname in ('receipt_upload','receipt_download')) as storage_policies,
  exists(select from pg_trigger where tgname='kara_receipt_metadata' and tgenabled='O') as receipt_tracking;
