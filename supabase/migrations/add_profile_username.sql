-- Jalankan sekali sebagai postgres di SQL Editor, setelah signup publik dimatikan.
-- Profil lama dan baru boleh belum memiliki username selama transisi.
BEGIN;
SET LOCAL lock_timeout = '5s';

DO $$
BEGIN
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.profiles'::regclass)
     OR NOT EXISTS (
       SELECT 1 FROM pg_trigger
       WHERE tgrelid = 'auth.users'::regclass
         AND tgname = 'on_auth_user_created'
         AND tgfoid = 'public.handle_new_user()'::regprocedure
         AND tgenabled IN ('O', 'A')
     ) THEN
    RAISE EXCEPTION 'Periksa RLS profiles dan trigger on_auth_user_created sebelum migrasi.';
  END IF;
END;
$$;

ALTER TABLE public.profiles
  ADD COLUMN username text COLLATE "C",
  ADD CONSTRAINT profiles_username_format
    CHECK (username IS NULL OR username ~ '^[a-z][a-z0-9_]{2,23}$'),
  ADD CONSTRAINT profiles_username_key UNIQUE (username);

-- Trigger on_auth_user_created tetap terpasang. Metadata pengguna tidak
-- menentukan hak akses. Hanya profil baru yang mendapat role awal cashier.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.profiles (id, role) VALUES (NEW.id, 'cashier');
  RETURN NEW;
END;
$$;

-- SECURITY INVOKER agar pemeriksaan di bawah memakai role pelaksana operasi.
CREATE FUNCTION public.guard_profile_username()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND OLD.username IS NOT NULL THEN
    IF NEW.username IS DISTINCT FROM OLD.username OR NEW.id IS DISTINCT FROM OLD.id THEN
      RAISE EXCEPTION 'Username yang sudah ditetapkan tidak dapat diubah atau dipindahkan.'
        USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
  END IF;

  IF NEW.username IS NOT NULL THEN
    IF current_user <> 'postgres' THEN
      RAISE EXCEPTION 'Penetapan username hanya melalui administrator database.'
        USING ERRCODE = '42501';
    END IF;
    NEW.username := lower(NEW.username COLLATE "C");
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER guard_profile_username
  BEFORE INSERT OR UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.guard_profile_username();

REVOKE EXECUTE ON FUNCTION public.guard_profile_username() FROM PUBLIC, anon, authenticated;

-- Hak tingkat tabel juga berlaku pada kolom baru. Pertahankan akses tulis
-- untuk tiga kolom lama sesuai policy RLS, tanpa memberi hak tulis username.
REVOKE INSERT, UPDATE, TRUNCATE, TRIGGER ON public.profiles FROM PUBLIC, anon, authenticated;
GRANT INSERT (id, role, created_at), UPDATE (id, role, created_at)
  ON public.profiles TO anon, authenticated;

COMMIT;
