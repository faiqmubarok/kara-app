-- Fase 2, setelah add_profile_username.sql. Hanya dipanggil Edge Function.
BEGIN;
SET LOCAL lock_timeout = '5s';

-- Pastikan kolom Fase 1 sudah tersedia sebelum membuat objek pendukung.
SELECT username FROM public.profiles LIMIT 0;

CREATE SCHEMA kara_auth;
REVOKE ALL ON SCHEMA kara_auth FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA kara_auth TO service_role;

-- Batas bersama untuk semua instance Edge. Simpan sidik sumber/username saja.
CREATE TABLE kara_auth.login_limits (
  bucket bytea PRIMARY KEY,
  attempts integer NOT NULL,
  expires_at timestamptz NOT NULL
);
CREATE INDEX login_limits_expiry ON kara_auth.login_limits (expires_at);
ALTER TABLE kara_auth.login_limits ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON kara_auth.login_limits FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON kara_auth.login_limits TO service_role;

CREATE FUNCTION public.prepare_username_login(p_username text, p_source text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  identity_key text;
  max_attempts integer;
  account_id uuid;
BEGIN
  IF p_username IS NULL OR p_username COLLATE "C" !~ '^[a-z][a-z0-9_]{2,23}$'
     OR p_source IS NULL OR length(p_source) NOT BETWEEN 1 AND 64 THEN
    RAISE EXCEPTION 'Parameter login tidak valid.' USING ERRCODE = '22023';
  END IF;

  DELETE FROM kara_auth.login_limits WHERE expires_at <= now();

  -- Batasi sumber dahulu agar satu sumber tidak membuat bucket tanpa batas.
  -- ON CONFLICT mengunci bucket; percobaan paralel tidak dapat melampaui kuota.
  FOR identity_key, max_attempts IN
    VALUES ('source:' || p_source, 30), ('username:' || p_username, 8)
  LOOP
    INSERT INTO kara_auth.login_limits AS limits (bucket, attempts, expires_at)
      VALUES (sha256(convert_to(identity_key, 'UTF8')), 1, now() + interval '5 minutes')
    ON CONFLICT (bucket) DO UPDATE SET attempts = limits.attempts + 1
      WHERE limits.attempts < max_attempts;
    IF NOT FOUND THEN
      RETURN jsonb_build_object('allowed', false);
    END IF;
  END LOOP;

  SELECT id INTO account_id FROM public.profiles WHERE username = p_username;
  RETURN jsonb_build_object('allowed', true, 'user_id', account_id);
END;
$$;

REVOKE ALL ON FUNCTION public.prepare_username_login(text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.prepare_username_login(text, text) TO service_role;
COMMIT;
