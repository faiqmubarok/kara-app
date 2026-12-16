-- Hanya baca. Jalankan sebelum dan sesudah menetapkan username.
SELECT
  count(u.id) AS total_auth_users,
  count(p.id) AS total_profiles,
  count(*) FILTER (WHERE p.role = 'admin') AS total_admin,
  count(*) FILTER (WHERE p.role = 'cashier') AS total_cashier,
  count(*) FILTER (WHERE u.id IS NULL OR p.id IS NULL) AS unmatched,
  count(*) FILTER (WHERE u.id IS NOT NULL AND nullif(btrim(u.email), '') IS NULL)
    AS without_email,
  count(*) FILTER (WHERE u.id IS NOT NULL AND u.email_confirmed_at IS NULL)
    AS unconfirmed_email,
  count(*) FILTER (WHERE p.id IS NOT NULL AND p.username IS NULL) AS without_username,
  (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.profiles'::regclass)
    AS rls_enabled,
  EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.profiles'::regclass
      AND tgname = 'guard_profile_username'
      AND tgenabled IN ('O', 'A')
  ) AS username_guard_enabled,
  NOT EXISTS (
    SELECT 1 FROM (VALUES ('anon'), ('authenticated')) AS client(db_role)
    WHERE has_column_privilege(db_role, 'public.profiles', 'username', 'INSERT,UPDATE')
       OR has_table_privilege(db_role, 'public.profiles', 'TRUNCATE,TRIGGER')
  ) AS client_writes_blocked
FROM auth.users u FULL JOIN public.profiles p ON p.id = u.id;
