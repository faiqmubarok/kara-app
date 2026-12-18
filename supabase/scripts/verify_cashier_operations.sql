-- Hanya baca. Semua kolom harus true setelah migrasi operasional kasir.
WITH rpc(signature) AS (
  VALUES ('public.get_cashier_daily_summary(date)'),
         ('public.get_product_badges()'),
         ('public.finalize_daily_cash(date,numeric,numeric,numeric,text)')
)
SELECT
  (SELECT column_default::numeric = 100000 FROM information_schema.columns
   WHERE table_schema = 'public' AND table_name = 'daily_cash_records'
     AND column_name = 'float_cash') AS float_default_ok,
  (SELECT bool_and(to_regprocedure(signature) IS NOT NULL
          AND has_function_privilege('authenticated', to_regprocedure(signature), 'EXECUTE')
          AND NOT has_function_privilege('anon', to_regprocedure(signature), 'EXECUTE'))
   FROM rpc) AS rpc_access_ok,
  (SELECT count(*) = 3 AND bool_and(relrowsecurity)
   FROM pg_class WHERE oid IN ('public.orders'::regclass, 'public.transactions'::regclass,
                               'public.daily_cash_records'::regclass)) AS rls_enabled,
  (SELECT count(*) = 7 FROM pg_policies WHERE schemaname = 'public' AND policyname IN (
    'daily_cash_admin_read', 'transactions_admin_read', 'transactions_admin_insert',
    'transactions_admin_update', 'orders_staff_read', 'orders_staff_insert', 'orders_staff_finish'
  )) AS policies_present,
  NOT has_any_column_privilege('authenticated', 'public.daily_cash_records', 'INSERT,UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.daily_cash_records', 'DELETE')
    AS cash_writes_rpc_only,
  NOT has_column_privilege('authenticated', 'public.profiles', 'role', 'INSERT,UPDATE')
    AS profile_role_locked,
  EXISTS (SELECT FROM pg_trigger WHERE tgrelid = 'public.orders'::regclass
          AND tgname = 'guard_closed_business_day' AND tgenabled IN ('O','A')) AS closing_guard_enabled;
