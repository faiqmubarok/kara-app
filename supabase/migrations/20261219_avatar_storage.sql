-- Jalankan sekali di SQL Editor proyek Kara. Tidak mengubah akses publik bucket.
BEGIN;

-- AuthService mengunggah objek baru: <uuid>.<versi>.<jpg|png>.
CREATE POLICY kara_avatar_insert_version
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'avatars'
  AND name ~ ('^' || (SELECT auth.uid())::text || '[.][0-9]+[.](jpg|png)$')
);

-- Storage memerlukan SELECT dan DELETE untuk membersihkan foto sebelumnya.
-- Sertakan nama lama <uuid>.<jpg|png> hanya jika pemiliknya juga cocok.
CREATE POLICY kara_avatar_read_own
ON storage.objects FOR SELECT TO authenticated
USING (
  bucket_id = 'avatars'
  AND owner_id = (SELECT auth.uid())::text
  AND name ~ ('^' || (SELECT auth.uid())::text || '([.][0-9]+)?[.](jpg|png)$')
);

CREATE POLICY kara_avatar_delete_own
ON storage.objects FOR DELETE TO authenticated
USING (
  bucket_id = 'avatars'
  AND owner_id = (SELECT auth.uid())::text
  AND name ~ ('^' || (SELECT auth.uid())::text || '([.][0-9]+)?[.](jpg|png)$')
);

COMMIT;
