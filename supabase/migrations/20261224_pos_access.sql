-- Sesudah cash_accounts. Baca katalog dan pesanan melalui proyeksi sesuai role.
begin;
set local lock_timeout='5s';
alter table public.products enable row level security;
create policy products_cost_admin on public.products as restrictive for all
  using (exists(select from public.profiles where id=(select auth.uid()) and role='admin'))
  with check (exists(select from public.profiles where id=(select auth.uid()) and role='admin'));
alter policy orders_staff_read on public.orders
  using (exists(select from public.profiles where id=(select auth.uid()) and role='admin'));
revoke insert,update(status,completed_at,cancelled_at) on public.orders from authenticated;
-- Fungsi ini sudah memeriksa role dan hanya mengembalikan id produk terbaik.
alter function public.get_product_badges() security definer;

create view public.pos_products with (security_barrier=true) as
select p.id,p.name,p.description,p.price,p.image_url,p.category_id,p.created_at,p.deleted_at,
  case when u.role='admin' then p.cost_price end cost_price,
  case when u.role='admin' then p.variant_groups else (
    select jsonb_agg(g || jsonb_build_object('options',coalesce((
      select jsonb_agg(o-'extraCost') from jsonb_array_elements(g->'options') o
    ),'[]'::jsonb))) from jsonb_array_elements(p.variant_groups) g
  ) end variant_groups,
  case when u.role='admin' then p.add_ons else (
    select jsonb_agg(a-'costPrice') from jsonb_array_elements(p.add_ons) a
  ) end add_ons
from public.products p join public.profiles u on u.id=auth.uid() and u.role in ('admin','cashier')
where p.deleted_at is null;

create view public.pos_orders with (security_barrier=true) as
select o.id,o.order_number,o.cashier_id,o.cashier_name,o.customer_name,o.table_number,o.status,
  o.subtotal,o.discount_amount,o.promo_id,o.promo_name,o.total,o.payment_method,o.cash_tendered,
  o.change_amount,o.notes,o.created_at,o.completed_at,o.cancelled_at,o.business_date,
  case when u.role='admin' then o.items else (
    select jsonb_agg(i-'unit_cost'-'cost_total') from jsonb_array_elements(o.items) i
  ) end items
from public.orders o join public.profiles u on u.id=auth.uid() and u.role in ('admin','cashier');
revoke all on public.pos_products,public.pos_orders from public,anon,authenticated;
grant select on public.pos_products,public.pos_orders to authenticated;

create function public.create_pos_order(p_order jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  u public.profiles := kara_cash.staff();
  o public.orders := jsonb_populate_record(null::public.orders,p_order);
  product public.products; item jsonb; items jsonb := '[]'; base numeric; extras numeric;
  order_id uuid; qty int; picked int;
begin
  if jsonb_typeof(o.items) is distinct from 'array' or jsonb_array_length(o.items)=0
    or not kara_cash.valid_amount(o.total) or o.total>o.subtotal then raise invalid_parameter_value; end if;
  perform kara_cash.guard(kara_cash.today(),true);
  for item in select value from jsonb_array_elements(o.items) loop
    select * into product from public.products where id=(item->>'product_id')::uuid and deleted_at is null;
    qty := (item->>'quantity')::int;
    if product.id is null or qty is null or qty<1 or jsonb_typeof(item->'variant_ids') is distinct from 'object'
      or jsonb_typeof(item->'addons') is distinct from 'array' then raise invalid_parameter_value; end if;
    select count(*),coalesce(product.cost_price,0)+coalesce(sum((opt->>'extraCost')::numeric),0)
      into picked,base from jsonb_array_elements(product.variant_groups) g
      cross join lateral jsonb_array_elements(g->'options') opt
      where item->'variant_ids'->>(g->>'id')=opt->>'id';
    if picked<>(select count(*) from jsonb_each(item->'variant_ids')) then raise exception 'product_changed'; end if;
    select count(*),coalesce(sum((a->>'costPrice')::numeric*(chosen->>'quantity')::int),0)
      into picked,extras from jsonb_array_elements(product.add_ons) a
      join jsonb_array_elements(item->'addons') chosen on a->>'id'=chosen->>'id'
      where (chosen->>'quantity')::int>0;
    if picked<>jsonb_array_length(item->'addons') then raise exception 'product_changed'; end if;
    items:=items||jsonb_build_array((item-'variant_ids'-'addons')||
      jsonb_build_object('unit_cost',base,'cost_total',base*qty+extras));
  end loop;
  insert into public.orders(order_number,cashier_id,cashier_name,customer_name,table_number,
    items,subtotal,discount_amount,promo_id,promo_name,total,payment_method,cash_tendered,change_amount,notes)
  values(o.order_number,u.id,coalesce(u.username,u.id::text),o.customer_name,o.table_number,
    items,o.subtotal,o.discount_amount,o.promo_id,o.promo_name,o.total,o.payment_method,
    o.cash_tendered,o.change_amount,o.notes) returning id into order_id;
  return (select to_jsonb(r) from public.pos_orders r where id=order_id);
end $$;

create function public.finish_pos_order(p_id uuid,p_status text) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
  perform kara_cash.staff();
  if p_status not in ('completed','cancelled') then raise invalid_parameter_value; end if;
  update public.orders set status=p_status,completed_at=case when p_status='completed' then now() end,
    cancelled_at=case when p_status='cancelled' then now() end where id=p_id and status='processing';
  if not found then raise exception 'refresh_required'; end if;
  return (select to_jsonb(r) from public.pos_orders r where id=p_id);
end $$;
revoke all on function public.create_pos_order(jsonb),public.finish_pos_order(uuid,text) from public,anon;
grant execute on function public.create_pos_order(jsonb),public.finish_pos_order(uuid,text) to authenticated;
commit;
