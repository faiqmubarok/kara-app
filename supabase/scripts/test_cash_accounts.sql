-- Khusus database uji kosong dengan auth.users simulasi. Semuanya di-rollback.
begin;
insert into auth.users(id) values ('10000000-0000-4000-8000-000000000001'),
 ('10000000-0000-4000-8000-000000000002'),('10000000-0000-4000-8000-000000000003');
insert into public.profiles(id,username,role) values
 ('10000000-0000-4000-8000-000000000001','owner_a','admin'),
 ('10000000-0000-4000-8000-000000000002','owner_b','admin'),
 ('10000000-0000-4000-8000-000000000003','kasir','cashier');
select set_config('test.day',kara_cash.today()::text,true);
insert into public.orders(order_number,status,subtotal,total,business_date) values('lama','completed',11000,11000,kara_cash.today()-1);
insert into public.products(id,name,price,cost_price,variant_groups,add_ons) values
 ('20000000-0000-4000-8000-000000000001','Kopi',10000,3000,
  '[{"id":"size","options":[{"id":"l","extraCost":1000}]}]','[{"id":"milk","costPrice":500}]');
set local role authenticated;
set local request.jwt.claim.sub='10000000-0000-4000-8000-000000000001';
select public.configure_cash(100000,'{"cashier_cash":200000,"business_cash":0,"gopay":0}');
set local request.jwt.claim.sub='10000000-0000-4000-8000-000000000003';
do $$
declare d date:=current_setting('test.day')::date; t public.transactions; s jsonb;
  owner_a uuid:='10000000-0000-4000-8000-000000000001'; cashier uuid:=auth.uid();
  transfer uuid:=gen_random_uuid();
  payment text; total numeric;
begin
  assert not exists(select from public.orders);
  assert not exists(select from public.products);
  assert (select cost_price is null and not (variant_groups->0->'options'->0 ? 'extraCost')
    and not (add_ons->0 ? 'costPrice') from public.pos_products);
  foreach payment in array array['cash','qris'] loop
    total:=case when payment='cash' then 500000 else 300000 end;
    s:=public.create_pos_order(jsonb_build_object('order_number',payment,'payment_method',payment,
      'subtotal',total,'total',total,'items','[{"product_id":"20000000-0000-4000-8000-000000000001",
      "product_name":"Kopi","unit_price":10000,"subtotal":20000,"quantity":2,
      "variant_ids":{"size":"l"},"addons":[{"id":"milk","quantity":3}]}]'::jsonb));
    s:=public.finish_pos_order((s->>'id')::uuid,'completed');
    assert s->>'status'='completed' and not (s->'items'->0 ? 'cost_total');
  end loop;
  begin
    perform public.post_cash_transaction(gen_random_uuid(),'owner_withdrawal','cashier_cash',1,'ilegal',d);
    raise exception 'Kasir bisa menarik uang';
  exception when insufficient_privilege then null; end;
  t:=public.post_cash_transaction(gen_random_uuid(),'expense','cashier_cash',80000,'Bahan',d);
  insert into storage.objects(bucket_id,name) values('expense-receipts',t.id::text||'.jpg');
  assert exists(select from public.expense_receipts where transaction_id=t.id);
  assert not exists(select from public.transactions);
  perform public.request_cash_transfer(transfer,'cashier_cash','business_cash',400000,0,owner_a,'Setor');
  assert public.cash_balances(d)='{"cashier_cash":620000}'::jsonb;
  assert (public.get_cashier_daily_summary(d)->>'pending')::boolean;
  begin
    perform public.finalize_daily_cash(d,620000,620000,'');
    raise exception 'Setoran tertunda tidak mengunci penutupan';
  exception when raise_exception then if sqlerrm<>'refresh_required' then raise; end if; end;
  begin
    perform public.resolve_cash_transfer(transfer,'confirmed');
    raise exception 'Kasir konfirmasi sendiri';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub',owner_a::text,true);
  assert (select (items->0->>'cost_total')::numeric=9500 from public.pos_orders where order_number='cash');
  perform public.review_cash_transaction(t.id,'verified',null,'Bahan','Stok',80000,t.updated_at);
  perform public.resolve_cash_transfer(transfer,'confirmed');
  begin
    perform public.resolve_cash_transfer(transfer,'confirmed');
    raise exception 'Transfer ganda';
  exception when raise_exception then if sqlerrm<>'refresh_required' then raise; end if; end;
  t:=public.post_cash_transaction(gen_random_uuid(),'owner_withdrawal','business_cash',100000,'Pribadi',d);
  assert t.actor='owner_a' and t.created_by=owner_a;
  perform public.request_cash_transfer(gen_random_uuid(),'business_cash','gopay',150000,2000,null,null);
  assert public.cash_balances(d)='{"cashier_cash":220000,"business_cash":148000,"gopay":450000,"bank":0}'::jsonb;
  assert (select sum(amount) from public.transactions where transaction_type='expense')=82000;
  begin
    perform public.request_cash_transfer(gen_random_uuid(),'business_cash','gopay',148000,1,null,null);
    raise exception 'Biaya tidak masuk validasi saldo';
  exception when raise_exception then if sqlerrm<>'insufficient_cash' then raise; end if; end;
  -- Seluruh arah lain dan selisih diuji dalam subtransaksi lalu dikembalikan.
  begin
    perform public.request_cash_transfer(gen_random_uuid(),'gopay','business_cash',50000,0,null,null);
    transfer:=gen_random_uuid();
    perform public.request_cash_transfer(transfer,'gopay','cashier_cash',10000,0,cashier,null);
    perform set_config('request.jwt.claim.sub',cashier::text,true);
    perform public.resolve_cash_transfer(transfer,'confirmed');
    transfer:=gen_random_uuid();
    perform public.request_cash_transfer(transfer,'cashier_cash','gopay',20000,0,owner_a,null);
    perform set_config('request.jwt.claim.sub',owner_a::text,true);
    perform public.resolve_cash_transfer(transfer,'confirmed');
    transfer:=gen_random_uuid();
    perform public.request_cash_transfer(transfer,'business_cash','cashier_cash',5000,0,cashier,null);
    perform set_config('request.jwt.claim.sub',cashier::text,true);
    perform public.resolve_cash_transfer(transfer,'confirmed');
    perform public.finalize_daily_cash(d,214000,215000,'Selisih kurang');
    assert (public.get_cashier_daily_summary(d+1)->>'opening_cash')::numeric=214000;
    assert (public.get_cashier_daily_summary(d)->>'expected_cash')::numeric=215000;
    raise exception 'selesai_simulasi';
  exception when raise_exception then if sqlerrm<>'selesai_simulasi' then raise; end if; end;
  perform set_config('request.jwt.claim.sub',cashier::text,true);
  s:=public.cash_dashboard(d,d);
  assert jsonb_array_length(s->'expenses')=1;
  assert (public.get_cashier_daily_summary(d)->>'expected_cash')::numeric=220000;
  perform public.finalize_daily_cash(d,220000,220000,'');
  assert (public.get_cashier_daily_summary(d+3)->>'opening_cash')::numeric=220000;
  begin
    perform public.finalize_daily_cash(d,220000,220000,'');
    raise exception 'Tutup kas ganda';
  exception when raise_exception then if sqlerrm<>'business_day_closed' then raise; end if; end;
  begin
    perform public.post_cash_transaction(gen_random_uuid(),'expense','cashier_cash',1,'terkunci',d);
    raise exception 'Kas masih terbuka';
  exception when raise_exception then if sqlerrm<>'business_day_closed' then raise; end if; end;
end $$;
rollback;
