-- Hanya baca. Nama berkas, isi foto, dan identitas pengguna tidak ditampilkan.
SELECT
  EXISTS (SELECT FROM storage.buckets WHERE id = 'avatars') AS bucket_exists,
  (SELECT public FROM storage.buckets WHERE id = 'avatars') AS public_urls_enabled,
  (SELECT relrowsecurity FROM pg_class WHERE oid = 'storage.objects'::regclass) AS rls_enabled,
  has_table_privilege('authenticated', 'storage.objects', 'INSERT') AS can_insert,
  EXISTS (
    SELECT FROM pg_policies
    WHERE schemaname = 'storage' AND tablename = 'objects'
      AND policyname = 'kara_avatar_insert_version' AND cmd = 'INSERT'
      AND 'authenticated' = ANY(roles)
  ) AS avatar_insert_policy,
  ARRAY(
    SELECT policyname FROM pg_policies
    WHERE schemaname = 'storage' AND tablename = 'objects'
      AND cmd IN ('INSERT', 'ALL') AND permissive = 'RESTRICTIVE'
      AND roles && ARRAY['authenticated', 'public']::name[]
  ) AS restrictive_insert_policies;
