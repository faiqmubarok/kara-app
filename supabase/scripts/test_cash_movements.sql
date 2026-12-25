-- Khusus fixture psql lokal, bukan SQL Editor.
begin;
insert into auth.users(id) values ('10000000-0000-4000-8000-000000000001'),
  ('10000000-0000-4000-8000-000000000002'),('10000000-0000-4000-8000-000000000003');
insert into public.profiles(id,username,role) values
  ('10000000-0000-4000-8000-000000000001','owner_a','admin'),
  ('10000000-0000-4000-8000-000000000002','owner_b','admin'),
  ('10000000-0000-4000-8000-000000000003','kasir','cashier');
select set_config('test.day',kara_cash.today()::text,true);
insert into public.products(id,name,price,cost_price,variant_groups,add_ons) values
  ('20000000-0000-4000-8000-000000000001','Kopi',10000,3000,'[]','[]');
insert into public.orders(order_number,status,subtotal,total,payment_method,business_date) values
  ('lama','completed',110000,110000,'cash',kara_cash.today()-2),
  ('qris','completed',300000,300000,'qris',kara_cash.today()-2),
  ('batal','cancelled',10000,10000,'cash',kara_cash.today()-2);
insert into public.transactions(transaction_type,amount,description,payment_method,transaction_date,business_date)
  select kind,amount,kind,method,kara_cash.today()-2,kara_cash.today()-2
  from (values ('income',100000,'cash'),('expense',10000,'cash'),
    ('income',20000,'qris'),('expense',20000,'qris')) v(kind,amount,method);
set local role authenticated;
set local request.jwt.claim.sub='10000000-0000-4000-8000-000000000003';
do $$
declare d date:=current_setting('test.day')::date; s jsonb;
begin
  -- Checkout tanpa baris cash_settings.
  assert public.cash_balances(d)='{"cashier_cash":200000}'::jsonb;
  s:=public.create_pos_order('{"order_number":"baru","payment_method":"cash",
    "subtotal":500000,"total":500000,"items":[{"product_id":"20000000-0000-4000-8000-000000000001",
    "product_name":"Kopi","quantity":50,"variant_ids":{},"addons":[]}]}');
  assert public.cash_balances(d)='{"cashier_cash":200000}'::jsonb;
  perform public.finish_pos_order((s->>'id')::uuid,'completed');
  assert public.cash_balances(d)='{"cashier_cash":700000}'::jsonb;
end $$;

reset role;
-- Simulasikan konfigurasi, selisih, setoran tertunda dan tutup kas dari versi lama.
insert into public.cash_settings(starts_on,initialized_by,updated_by)
  values(kara_cash.today()-1,auth.uid(),auth.uid());
insert into public.cash_transfers(kind,source,destination,amount,status,business_date,created_by,actor) values
  ('opening',null,'business_cash',-110000,'confirmed',kara_cash.today()-1,auth.uid(),'lama'),
  ('opening',null,'cashier_cash',300000,'confirmed',kara_cash.today()-1,auth.uid(),'lama'),
  ('variance',null,'cashier_cash',-5000,'confirmed',kara_cash.today(),auth.uid(),'lama'),
  ('transfer','cashier_cash','business_cash',50000,'pending',kara_cash.today(),auth.uid(),'lama');
insert into public.daily_cash_records(business_date,is_finalized,closing_cash_expected)
  values(kara_cash.today(),true,999999);
set local role authenticated;
do $$
declare d date:=current_setting('test.day')::date; t public.transactions; s jsonb;
  cashier uuid:=auth.uid(); id1 uuid:=gen_random_uuid();
begin
  assert public.cash_balances(d)='{"cashier_cash":700000}'::jsonb;
  assert (public.get_cashier_daily_summary(d)->>'opening_cash')::numeric=200000;
  assert (public.get_cashier_daily_summary(d)->>'expected_cash')::numeric=700000;
  begin
    perform public.cash_movements('business_cash',d);
    raise exception 'Saldo owner terlihat kasir';
  exception when insufficient_privilege then null; end;
  begin
    perform public.transfer_cash(id1,'cashier_cash','business_cash',400000,0,'Setor');
    raise exception 'Kasir bisa transfer';
  exception when insufficient_privilege then null; end;
  t:=public.post_cash_transaction(gen_random_uuid(),'expense','cashier_cash',80000,'Bahan',d);
  insert into storage.objects(bucket_id,name) values('expense-receipts',t.id::text||'.jpg');
  assert exists(select from public.expense_receipts where transaction_id=t.id);
  assert public.cash_balances(d)='{"cashier_cash":620000}'::jsonb;
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
  assert not exists(select from public.cash_transfers);
  begin
    perform public.review_cash_transaction(t.id,'verified',null,'Bahan','Modal',80000,t.updated_at);
    raise exception 'Kategori pemasukan diterima untuk belanja';
  exception when invalid_parameter_value then null; end;
  perform public.review_cash_transaction(t.id,'verified',null,'Bahan','Bahan Baku',80000,t.updated_at);
  perform public.transfer_cash(id1,'cashier_cash','business_cash',400000,0,'Setor');
  assert (select status='confirmed' and recipient_id is null and actor='owner_a'
    from public.cash_transfers where id=id1);
  begin
    perform public.transfer_cash(id1,'cashier_cash','business_cash',2000,0,null);
    raise exception 'Transfer ganda';
  exception when unique_violation then null; end;
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
  t:=public.post_cash_transaction(gen_random_uuid(),'owner_withdrawal','business_cash',100000,'Pribadi',d);
  assert t.actor='owner_b' and t.created_by=auth.uid();
  perform public.transfer_cash(gen_random_uuid(),'business_cash','gopay',150000,2000,null);
  assert public.cash_balances(d)='{"cashier_cash":220000,"business_cash":148000,"gopay":450000,"bank":0}'::jsonb;
  assert (select sum(amount) from public.transactions where transaction_type='expense' and business_date=d)=82000;
  begin
    perform public.transfer_cash(gen_random_uuid(),'business_cash','gopay',148000,1,null);
    raise exception 'Biaya tidak masuk validasi saldo';
  exception when raise_exception then if sqlerrm<>'insufficient_cash' then raise; end if; end;
  begin
    perform public.transfer_cash(gen_random_uuid(),'gopay','gopay',1000,0,null);
    raise exception 'Sumber sama dengan tujuan';
  exception when invalid_parameter_value then null; end;
  perform public.transfer_cash(gen_random_uuid(),'gopay','business_cash',50000,0,null);
  perform public.transfer_cash(gen_random_uuid(),'gopay','cashier_cash',10000,0,null);
  perform public.transfer_cash(gen_random_uuid(),'cashier_cash','gopay',20000,0,null);
  perform public.transfer_cash(gen_random_uuid(),'business_cash','cashier_cash',5000,0,null);
  assert public.cash_balances(d)='{"cashier_cash":215000,"business_cash":193000,"gopay":410000,"bank":0}'::jsonb;
  assert (select count(*) from public.cash_transfers)=6;
  s:=public.monthly_cash_movements(d);
  assert s->'balances'=public.cash_balances(d);
  assert (select count(*) from jsonb_array_elements(s->'history') m where m ? 'destination')=6;
  assert s->'history' @> '[{"transaction":{"actor":"owner_b","transaction_type":"owner_withdrawal"}},
    {"transaction":{"category":"Bahan Baku"}}]'::jsonb;
  assert (select sum((m->>'amount')::numeric) from jsonb_array_elements(s->'history') m
    where not m ? 'destination')=818000-
    (select sum(value::numeric) from jsonb_each_text(s->'opening'));
  perform set_config('request.jwt.claim.sub',cashier::text,true);
  assert not exists(select from public.cash_transfers);
  s:=public.monthly_cash_movements(d);
  assert s->'balances'='{"cashier_cash":215000}'::jsonb;
  assert not exists(select from jsonb_array_elements(s->'history') m where
    m ? 'destination' or m->>'account'<>'cashier_cash' or
    (m ? 'transaction' and m->'transaction'->>'created_by' is distinct from cashier::text));
  assert s->'history' @> '[{"transaction":{"category":"Bahan Baku"}}]'::jsonb;
  begin
    perform public.post_cash_transaction(gen_random_uuid(),'expense','cashier_cash',1000,'Tes',d,'Operasional');
    raise exception 'Kasir menetapkan kategori sendiri';
  exception when invalid_parameter_value then null; end;
  s:=public.cash_movements('cashier_cash',d);
  assert (s->>'balance')::numeric=215000 and (s->>'opening')::numeric=200000;
  assert jsonb_array_length(s->'history')=6;
  assert s->'history' @> '[{"description":"Dari Kas GoPay","amount":10000},
    {"description":"Ke Kas Tunai","amount":-400000},{"expense":{"review_status":"verified"}}]'::jsonb;
  assert not exists(select from jsonb_array_elements(s->'history') m where m->>'created_at' is null);
  s:=public.cash_movements('cashier_cash',d-1);
  assert s->'history'='[]'::jsonb and (s->>'balance')::numeric=215000;
  assert (public.get_cashier_daily_summary(d+3)->>'opening_cash')::numeric=215000;
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
  select * into strict t from public.transactions where account_code is null
    and transaction_type='income' and payment_method='cash';
  t:=public.review_cash_transaction(t.id,'classified',null,p_category=>'Modal',p_version=>t.updated_at);
  assert t.category='Modal' and (public.cash_balances(d)->>'cashier_cash')::numeric=215000;
  perform public.review_cash_transaction(t.id,'cancelled','Salah catat',p_version=>t.updated_at);
  assert (public.cash_balances(d)->>'cashier_cash')::numeric=115000;
  begin
    perform public.post_cash_transaction(gen_random_uuid(),'income','gopay',10000,'Tanpa kategori',d);
    raise exception 'Pemasukan baru tanpa kategori';
  exception when invalid_parameter_value then null; end;
  t:=public.post_cash_transaction(gen_random_uuid(),'expense','gopay',10000,'Susu',d,'Bahan Baku');
  assert t.category='Bahan Baku';
  s:=public.monthly_cash_movements(date_trunc('month',d)::date-1);
  assert (s->'balances'->>'gopay')::numeric=400000;
  assert not exists(select from jsonb_array_elements(s->'history') m where
    (m->>'business_date')::date>=date_trunc('month',d)::date);
end $$;
rollback;
