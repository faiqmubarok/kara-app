-- Jalankan sekali setelah migrasi username, transaksi, business_date dan kas harian.
-- Nilai kas yang sudah tersimpan tidak ditulis ulang.
BEGIN;
SET LOCAL lock_timeout = '5s';

ALTER TABLE public.daily_cash_records ALTER COLUMN float_cash SET DEFAULT 100000;
ALTER TABLE public.orders ALTER COLUMN business_date SET DEFAULT
  ((now() AT TIME ZONE 'Asia/Jakarta' - interval '6 hours')::date);

-- Profil dibuat oleh trigger Auth dan dikelola lewat Dashboard.
REVOKE INSERT (id, role, created_at), UPDATE (id, role, created_at)
  ON public.profiles FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.profiles FROM PUBLIC, anon, authenticated;

-- Tabel lama hanya arsip. Data keuangan dan hasil final hanya untuk admin.
REVOKE ALL ON public.incomes_legacy, public.expenses_legacy
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.transactions, public.daily_cash_records, public.orders
  FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.daily_cash_records TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.transactions TO authenticated;
GRANT SELECT, INSERT, UPDATE (status, completed_at, cancelled_at)
  ON public.orders TO authenticated;

DROP POLICY daily_cash_select ON public.daily_cash_records;
DROP POLICY daily_cash_insert ON public.daily_cash_records;
DROP POLICY daily_cash_update ON public.daily_cash_records;
CREATE POLICY daily_cash_admin_read ON public.daily_cash_records FOR SELECT TO authenticated
  USING (EXISTS (SELECT FROM public.profiles WHERE id = (SELECT auth.uid()) AND role = 'admin'));

DROP POLICY transactions_select ON public.transactions;
DROP POLICY transactions_insert ON public.transactions;
DROP POLICY transactions_update_own ON public.transactions;
CREATE POLICY transactions_admin_read ON public.transactions FOR SELECT TO authenticated
  USING (EXISTS (SELECT FROM public.profiles WHERE id = (SELECT auth.uid()) AND role = 'admin'));
CREATE POLICY transactions_admin_insert ON public.transactions FOR INSERT TO authenticated
  WITH CHECK (created_by = (SELECT auth.uid()) AND EXISTS (
    SELECT FROM public.profiles WHERE id = (SELECT auth.uid()) AND role = 'admin'
  ));
CREATE POLICY transactions_admin_update ON public.transactions FOR UPDATE TO authenticated
  USING (created_by = (SELECT auth.uid()) AND EXISTS (
    SELECT FROM public.profiles WHERE id = (SELECT auth.uid()) AND role = 'admin'
  ));

DROP POLICY "read orders" ON public.orders;
DROP POLICY "insert orders" ON public.orders;
DROP POLICY "update orders" ON public.orders;
CREATE POLICY orders_staff_read ON public.orders FOR SELECT TO authenticated
  USING (EXISTS (SELECT FROM public.profiles WHERE id = (SELECT auth.uid()) AND role IN ('admin','cashier')));
CREATE POLICY orders_staff_insert ON public.orders FOR INSERT TO authenticated
  WITH CHECK (cashier_id = (SELECT auth.uid()) AND status = 'processing'
    AND completed_at IS NULL AND cancelled_at IS NULL
    AND business_date = (now() AT TIME ZONE 'Asia/Jakarta' - interval '6 hours')::date
    AND EXISTS (SELECT FROM public.profiles WHERE id = (SELECT auth.uid()) AND role IN ('admin','cashier')));
CREATE POLICY orders_staff_finish ON public.orders FOR UPDATE TO authenticated
  USING (status = 'processing' AND EXISTS (
    SELECT FROM public.profiles WHERE id = (SELECT auth.uid()) AND role IN ('admin','cashier')
  ))
  WITH CHECK (
    (status = 'completed' AND completed_at IS NOT NULL AND cancelled_at IS NULL) OR
    (status = 'cancelled' AND cancelled_at IS NOT NULL AND completed_at IS NULL)
  );

-- Setelah tutup kas, pesanan baru maupun perubahan status tidak boleh
-- mengubah rekap. Kunci per tanggal yang sama juga diambil saat finalisasi.
CREATE FUNCTION public.guard_closed_business_day() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  PERFORM pg_advisory_xact_lock(61217, NEW.business_date - date '2000-01-01');
  IF EXISTS (SELECT FROM public.daily_cash_records
             WHERE business_date = NEW.business_date AND is_finalized) THEN
    RAISE EXCEPTION 'business_day_closed';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.guard_closed_business_day() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER guard_closed_business_day BEFORE INSERT OR UPDATE OF status ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.guard_closed_business_day();

-- Peringkat global, tanpa mengirim volume penjualan ke katalog.
CREATE FUNCTION public.get_product_badges() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path = '' AS $$
DECLARE
  today date := (now() AT TIME ZONE 'Asia/Jakarta' - interval '6 hours')::date;
  winner uuid;
BEGIN
  IF NOT EXISTS (SELECT FROM public.profiles WHERE id = auth.uid() AND role IN ('admin','cashier')) THEN
    RAISE insufficient_privilege;
  END IF;
  SELECT p.id INTO winner
  FROM public.orders o
  CROSS JOIN LATERAL jsonb_array_elements(
    CASE WHEN jsonb_typeof(o.items) = 'array' THEN o.items ELSE '[]'::jsonb END
  ) item
  JOIN public.products p ON p.id::text = item->>'product_id' AND p.deleted_at IS NULL
  WHERE o.business_date BETWEEN today - 29 AND today
    AND o.status = 'completed' AND item->>'quantity' ~ '^[1-9][0-9]*$'
  GROUP BY p.id
  ORDER BY sum((item->>'quantity')::numeric) DESC, count(DISTINCT o.id) DESC, p.id
  LIMIT 1;
  RETURN jsonb_build_object('as_of', now(), 'best_seller_id', winner);
END;
$$;

-- Laporan dan finalisasi memakai perhitungan laci yang sama. Tidak ada
-- penulisan saat membuka laporan, termasuk ketika kasir mengecek uang fisik.
CREATE FUNCTION public.get_cashier_daily_summary(p_date date) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  today date := (now() AT TIME ZONE 'Asia/Jakarta' - interval '6 hours')::date;
  previous_date date;
  opening numeric;
  closed public.daily_cash_records%ROWTYPE;
  result jsonb;
BEGIN
  IF NOT EXISTS (SELECT FROM public.profiles WHERE id = auth.uid() AND role IN ('admin','cashier')) THEN
    RAISE insufficient_privilege;
  END IF;
  IF p_date IS NULL OR NOT isfinite(p_date) THEN RAISE invalid_parameter_value; END IF;
  SELECT * INTO closed FROM public.daily_cash_records WHERE business_date = p_date AND is_finalized;
  SELECT business_date, float_cash INTO previous_date, opening
  FROM public.daily_cash_records
  WHERE business_date < p_date AND is_finalized ORDER BY business_date DESC LIMIT 1;
  opening := coalesce(closed.opening_cash, opening, 100000);

  WITH day_orders AS (
    SELECT status, total, payment_method, items, created_at FROM public.orders WHERE business_date = p_date
  ), sales AS (
    SELECT count(*) FILTER (WHERE status = 'completed') AS completed,
           count(*) FILTER (WHERE status = 'processing') AS processing,
           count(*) FILTER (WHERE status = 'cancelled') AS cancelled,
           coalesce(sum(total) FILTER (WHERE status = 'completed' AND payment_method = 'cash'), 0) AS cash,
           coalesce(sum(total) FILTER (WHERE status = 'completed' AND payment_method = 'qris'), 0) AS qris
    FROM day_orders
  ), sold AS (
    SELECT item->>'product_id' AS id,
           (array_agg(item->>'product_name' ORDER BY o.created_at DESC))[1] AS name,
           sum((item->>'quantity')::numeric) AS qty
    FROM day_orders o
    CROSS JOIN LATERAL jsonb_array_elements(
      CASE WHEN jsonb_typeof(o.items) = 'array' THEN o.items ELSE '[]'::jsonb END
    ) item
    WHERE o.status = 'completed' AND item->>'quantity' ~ '^[1-9][0-9]*$'
    GROUP BY item->>'product_id'
  )
  SELECT jsonb_build_object(
    'business_date', p_date, 'is_today', p_date = today,
    'is_finalized', coalesce(closed.is_finalized, false),
    'previous_unclosed', closed.id IS NULL AND EXISTS (
      SELECT FROM public.orders WHERE business_date < p_date
        AND (previous_date IS NULL OR business_date > previous_date)
    ),
    'completed_count', completed, 'processing_count', processing, 'cancelled_count', cancelled,
    'cash_sales', cash, 'qris_sales', qris, 'opening_cash', opening,
    'expected_cash', coalesce(closed.closing_cash_expected, opening + cash),
    'products', coalesce((SELECT jsonb_agg(jsonb_build_object('name', name, 'qty', qty)
                 ORDER BY qty DESC, name, id) FROM sold), '[]'::jsonb)
  ) INTO result FROM sales;
  RETURN result;
END;
$$;

-- Publikasi satu kali. Nominal pada layar hanya pembanding, bukan sumber saldo.
CREATE FUNCTION public.finalize_daily_cash(
  p_date date, p_actual numeric, p_float numeric, p_expected numeric, p_notes text DEFAULT NULL
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  summary jsonb;
  expected numeric;
BEGIN
  IF NOT EXISTS (SELECT FROM public.profiles WHERE id = auth.uid() AND role = 'admin') THEN
    RAISE insufficient_privilege;
  END IF;
  IF p_date IS NULL OR NOT isfinite(p_date)
     OR p_date > (now() AT TIME ZONE 'Asia/Jakarta' - interval '6 hours')::date
     OR p_actual IS NULL OR NOT (p_actual >= 0 AND p_actual < 'Infinity'::numeric)
     OR p_float IS NULL OR NOT (p_float >= 0 AND p_float < 'Infinity'::numeric)
     OR trunc(p_actual) <> p_actual OR trunc(p_float) <> p_float THEN
    RAISE invalid_parameter_value;
  END IF;
  -- Urutkan finalisasi antarperangkat dan tahan perubahan order selama snapshot.
  LOCK TABLE public.daily_cash_records IN SHARE ROW EXCLUSIVE MODE;
  PERFORM pg_advisory_xact_lock(61217, p_date - date '2000-01-01');
  IF EXISTS (SELECT FROM public.daily_cash_records WHERE business_date = p_date AND is_finalized) THEN
    RAISE EXCEPTION 'already_finalized';
  END IF;
  summary := public.get_cashier_daily_summary(p_date);
  expected := (summary->>'expected_cash')::numeric;
  IF expected IS DISTINCT FROM p_expected OR (summary->>'processing_count')::int > 0 THEN
    RAISE EXCEPTION 'refresh_required';
  END IF;
  INSERT INTO public.daily_cash_records (
    business_date, opening_cash, closing_cash_actual, closing_cash_expected,
    cash_variance, cash_deposited, float_cash, is_finalized, finalized_at, finalized_by, notes
  ) VALUES (
    p_date, (summary->>'opening_cash')::numeric, p_actual, expected,
    p_actual - expected, p_actual - p_float, p_float, true, now(), auth.uid(), nullif(trim(p_notes), '')
  ) ON CONFLICT (business_date) DO UPDATE SET
    opening_cash = excluded.opening_cash, closing_cash_actual = excluded.closing_cash_actual,
    closing_cash_expected = excluded.closing_cash_expected, cash_variance = excluded.cash_variance,
    cash_deposited = excluded.cash_deposited, float_cash = excluded.float_cash,
    is_finalized = true, finalized_at = excluded.finalized_at, finalized_by = excluded.finalized_by,
    notes = excluded.notes;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_product_badges(), public.get_cashier_daily_summary(date),
  public.finalize_daily_cash(date,numeric,numeric,numeric,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_product_badges(), public.get_cashier_daily_summary(date),
  public.finalize_daily_cash(date,numeric,numeric,numeric,text) TO authenticated;
COMMIT;
