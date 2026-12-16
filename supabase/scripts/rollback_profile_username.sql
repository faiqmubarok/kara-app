-- Hanya sebelum ada username dan sebelum aplikasi baru dirilis.
-- Setelah penetapan pertama, rollback lewat aplikasi (lihat panduan).
-- Role awal cashier yang aman tetap berlaku untuk akun baru.
BEGIN;
SET LOCAL lock_timeout = '5s';
LOCK TABLE public.profiles IN ACCESS EXCLUSIVE MODE;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.profiles WHERE username IS NOT NULL)
     OR to_regprocedure('public.prepare_username_login(text,text)') IS NOT NULL THEN
    RAISE EXCEPTION 'Username terisi atau Fase 2 sudah dimulai. Gunakan rollback aplikasi ke login email.';
  END IF;
END;
$$;

DROP TRIGGER guard_profile_username ON public.profiles;
DROP FUNCTION public.guard_profile_username();
ALTER TABLE public.profiles DROP COLUMN username;

-- Kembalikan hak tulis pada skema awal, tanpa membuka TRUNCATE dan TRIGGER.
REVOKE INSERT (id, role, created_at), UPDATE (id, role, created_at)
  ON public.profiles FROM anon, authenticated;
GRANT INSERT, UPDATE ON public.profiles TO anon, authenticated;

COMMIT;
