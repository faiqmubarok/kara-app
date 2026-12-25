-- Sesudah ketiga migrasi 24 Desember. Data asli dan arsip tidak diubah.
begin;
set local lock_timeout = '5s';
select pg_advisory_xact_lock(61224,1);

-- Nonaktifkan alur lama, termasuk untuk klien yang belum diperbarui.
revoke execute on function
  public.configure_cash(numeric,jsonb),
  public.finalize_daily_cash(date,numeric,numeric,text),
  public.request_cash_transfer(uuid,text,text,numeric,numeric,uuid,text),
  public.resolve_cash_transfer(uuid,text),
  public.cash_dashboard(date,date)
from public, anon, authenticated;

alter policy transfers_admin_read on public.cash_transfers using (
  kind='transfer' and status='confirmed' and
  exists(select from public.profiles where id=(select auth.uid()) and role='admin')
);

-- Parameter kedua dipertahankan untuk RPC checkout dan transaksi yang sudah ada.
create or replace function kara_cash.guard(d date, drawer boolean) returns void
language plpgsql set search_path='' as $$
begin
  perform pg_advisory_xact_lock(61224,1);
  if d is null or not isfinite(d) or d>kara_cash.today() then raise invalid_parameter_value; end if;
end $$;

create or replace function public.guard_closed_business_day() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  perform kara_cash.guard(new.business_date,true);
  return new;
end $$;

-- Kantong eksplisit tetap dihormati. Transaksi tunai sebelum ada kantong
-- mengikuti kasir. Hanya perpindahan nyata yang mengubah saldo kedua sisi.
create or replace function kara_cash.account_for(code text,method text) returns text
language sql immutable set search_path='' as $$
  select coalesce(code,case method when 'cash' then 'cashier_cash'
    when 'qris' then 'gopay' else 'bank' end)
$$;
revoke all on function kara_cash.account_for(text,text) from public,anon,authenticated;

create or replace view kara_cash.ledger as
  select business_date, kara_cash.account_for(null,payment_method) account,
    total delta, 'sale' kind, order_number description, coalesce(completed_at,created_at) created_at,id
    from public.orders where status='completed'
  union all
  select business_date,kara_cash.account_for(account_code,payment_method),
    case transaction_type when 'income' then amount else -amount end,transaction_type,description,created_at,id
    from public.transactions where deleted_at is null
  union all
  select t.business_date,t.destination,t.amount,'incoming','Dari '||a.label,coalesce(t.resolved_at,t.created_at),t.id
    from public.cash_transfers t join public.cash_accounts a on a.code=t.source
    where t.status='confirmed' and t.kind='transfer'
  union all
  select t.business_date,t.source,-t.amount,'outgoing','Ke '||a.label,coalesce(t.resolved_at,t.created_at),t.id
    from public.cash_transfers t join public.cash_accounts a on a.code=t.destination
    where t.status='confirmed' and t.kind='transfer';

create or replace function public.cash_balances(p_date date) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare u public.profiles := kara_cash.staff();
begin
  return (select jsonb_object_agg(a.code,coalesce(b.total,0)) from public.cash_accounts a
    left join (select account,sum(delta) total from kara_cash.ledger where business_date<=p_date group by account) b
    on b.account=a.code where u.role='admin' or a.code='cashier_cash');
end $$;

-- Pembatalan pemasukan lama dan koreksi belanja harus memeriksa kantong
-- yang sama dengan ledger, meskipun account_code pada data lama masih null.
create or replace function public.review_cash_transaction(p_id uuid,p_action text,p_reason text,
  p_description text default null,p_category text default null,p_amount numeric default null,
  p_version timestamptz default null) returns public.transactions
language plpgsql security definer set search_path='' as $$
declare u public.profiles := kara_cash.staff(true); t public.transactions; result public.transactions;
  account text;
begin
  perform pg_advisory_xact_lock(61224,1);
  select * into t from public.transactions where id=p_id and deleted_at is null and fee_for is null for update;
  if not found or t.updated_at is distinct from p_version then raise exception 'refresh_required'; end if;
  account:=kara_cash.account_for(t.account_code,t.payment_method);
  if p_action='cancelled' or p_amount is distinct from t.amount and p_amount is not null then
    perform kara_cash.guard(t.business_date,account='cashier_cash');
    if nullif(trim(p_reason),'') is null then raise exception 'reason_required'; end if;
  end if;
  if p_action='cancelled' then
    if t.transaction_type='income' then perform kara_cash.check_funds(account,t.business_date,t.amount); end if;
    update public.transactions set deleted_at=now(),cancelled_by=u.id,cancelled_reason=trim(p_reason)
      where id=p_id returning * into result;
  elsif p_action in ('verified','needs_correction') and t.transaction_type='expense' then
    if not kara_cash.valid_amount(p_amount) or p_amount=0 or nullif(trim(p_description),'') is null
      then raise invalid_parameter_value; end if;
    perform kara_cash.check_funds(account,t.business_date,p_amount-t.amount);
    if (p_action='needs_correction' or t.description<>trim(p_description)) and nullif(trim(p_reason),'') is null
      then raise exception 'reason_required'; end if;
    update public.transactions set description=trim(p_description),category=nullif(trim(p_category),''),
      amount=p_amount,review_status=p_action,reviewed_by=u.id,reviewed_at=now() where id=p_id returning * into result;
  else raise invalid_parameter_value; end if;
  insert into public.cash_reviews(transaction_id,reviewed_by,actor,reason,previous_data,new_data)
    values(p_id,u.id,coalesce(u.username,u.id::text),nullif(trim(p_reason),''),to_jsonb(t),to_jsonb(result));
  return result;
end $$;

create or replace function public.transfer_cash(p_id uuid,p_source text,p_destination text,
  p_amount numeric,p_fee numeric,p_notes text) returns void
language plpgsql security definer set search_path='' as $$
declare u public.profiles := kara_cash.staff(true); d date := kara_cash.today();
begin
  perform kara_cash.guard(d,false);
  if not kara_cash.valid_amount(p_amount) or p_amount=0 or not kara_cash.valid_amount(p_fee)
    or (select count(*) from public.cash_accounts where active and code in (p_source,p_destination))<>2
    then raise invalid_parameter_value; end if;
  perform kara_cash.check_funds(p_source,d,p_amount+p_fee);
  insert into public.cash_transfers(id,source,destination,amount,fee,status,business_date,
    notes,created_by,actor,resolved_by,resolved_at)
  values(p_id,p_source,p_destination,p_amount,p_fee,'confirmed',d,nullif(trim(p_notes),''),
    u.id,coalesce(u.username,u.id::text),u.id,now());
  if p_fee>0 then
    insert into public.transactions(transaction_type,amount,description,payment_method,account_code,
      transaction_date,business_date,created_by,actor,fee_for,review_status)
      select 'expense',p_fee,'Biaya admin transfer',method,p_source,d,d,
        u.id,coalesce(u.username,u.id::text),p_id,'verified' from public.cash_accounts where code=p_source;
  end if;
end $$;

-- Satu tanggal bisnis, satu kantong. Saldo saat ini tidak mengikuti filter tanggal.
create or replace function public.cash_movements(p_account text,p_date date) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare u public.profiles := kara_cash.staff(); result jsonb;
begin
  if u.role='cashier' and p_account is distinct from 'cashier_cash' then raise insufficient_privilege; end if;
  if p_date is null or not isfinite(p_date) or p_date>kara_cash.today()
    or not exists(select from public.cash_accounts where code=p_account) then raise invalid_parameter_value; end if;
  select jsonb_build_object(
    'balance',coalesce(sum(l.delta),0),
    'opening',coalesce(sum(l.delta) filter(where l.business_date<p_date),0),
    'history',coalesce(jsonb_agg(jsonb_build_object(
      'created_at',l.created_at,'amount',l.delta,
      'description',case
        when l.kind='sale' then 'Penjualan '||l.description
        when u.role='cashier' and l.kind='owner_withdrawal' then 'Penarikan owner'
        when u.role='cashier' and l.kind='income' then 'Pemasukan'
        else l.description end,
      'expense',to_jsonb(t)
    ) order by l.created_at desc,l.id desc) filter(where l.business_date=p_date),'[]'::jsonb)
  ) into result
  from kara_cash.ledger l left join public.transactions t
    on l.business_date=p_date and l.kind='expense' and t.id=l.id and t.fee_for is null
    and t.created_by=u.id and u.role='cashier'
  where l.account=p_account and l.business_date<=kara_cash.today();
  return result;
end $$;

create or replace function public.get_cashier_daily_summary(p_date date) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare
  -- Pakai kembali agregasi produk dan pesanan. Abaikan snapshot kas lama.
  sales jsonb := kara_cash.get_cashier_daily_summary(p_date);
  opening numeric := kara_cash.balance('cashier_cash',p_date-1);
  events jsonb; change numeric;
begin
  select jsonb_object_agg(kind,total),sum(total) into events,change from
    (select kind,sum(delta) total from kara_cash.ledger where business_date=p_date
      and account='cashier_cash' group by kind) moves;
  return (sales-'is_finalized'-'previous_unclosed') || jsonb_build_object(
    'opening_cash',opening,'expected_cash',opening+coalesce(change,0),'events',coalesce(events,'{}'::jsonb));
end $$;

revoke all on function public.transfer_cash(uuid,text,text,numeric,numeric,text),
  public.cash_movements(text,date) from public,anon;
grant execute on function public.transfer_cash(uuid,text,text,numeric,numeric,text),
  public.cash_movements(text,date) to authenticated;
notify pgrst, 'reload schema';
commit;
