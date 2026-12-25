-- Sesudah 20261217_cashier_operations.sql. Aktivasi saldo awal lewat tab Kas.
begin;
set local lock_timeout = '5s';
create schema kara_cash;
revoke all on schema kara_cash from public, anon, authenticated;

create table public.cash_accounts (
  code text primary key, label text not null, method text not null
    check (method in ('cash','qris','bank')), active boolean not null default true
);
insert into public.cash_accounts values
  ('cashier_cash','Kas Kasir','cash',true), ('business_cash','Kas Tunai','cash',true),
  ('gopay','Kas GoPay','qris',true), ('bank','Bank (lama)','bank',false);

create table public.cash_settings (
  singleton boolean primary key default true check (singleton),
  starts_on date not null, minimum numeric not null default 100000 check (minimum >= 0),
  initialized_by uuid not null references auth.users, updated_by uuid not null references auth.users,
  updated_at timestamptz not null default now()
);
-- Satu baris per perpindahan. Penyesuaian bertanda hanya mempunyai tujuan.
create table public.cash_transfers (
  id uuid primary key default gen_random_uuid(),
  kind text not null default 'transfer' check (kind in ('transfer','opening','variance')),
  source text references public.cash_accounts, destination text not null references public.cash_accounts,
  amount numeric not null, fee numeric not null default 0 check (fee >= 0),
  status text not null check (status in ('pending','confirmed','cancelled','rejected')),
  business_date date not null, notes text,
  created_by uuid not null references auth.users, actor text not null,
  recipient_id uuid references auth.users, recipient text,
  resolved_by uuid references auth.users, resolved_at timestamptz, created_at timestamptz not null default now(),
  check ((kind = 'transfer' and source is not null and source <> destination and amount > 0)
    or (kind <> 'transfer' and source is null and fee = 0 and status = 'confirmed'))
);
create index cash_transfers_day on public.cash_transfers (business_date,status);
alter table public.daily_cash_records add column rolling boolean not null default false,
  add column finalized_name text;
alter table public.transactions
  add column account_code text references public.cash_accounts,
  add column actor text,
  add column fee_for uuid unique references public.cash_transfers,
  add column category text,
  add column review_status text check (review_status in ('pending_verification','verified','needs_correction')),
  add column reviewed_by uuid references auth.users, add column reviewed_at timestamptz,
  add column cancelled_by uuid references auth.users;
create table public.cash_reviews (
  id uuid primary key default gen_random_uuid(), transaction_id uuid not null references public.transactions,
  reviewed_by uuid not null references auth.users, actor text not null, reason text,
  previous_data jsonb not null, new_data jsonb not null, created_at timestamptz not null default now()
);
create index cash_reviews_tx on public.cash_reviews (transaction_id);

alter table public.cash_accounts enable row level security;
alter table public.cash_settings enable row level security;
alter table public.cash_transfers enable row level security;
alter table public.cash_reviews enable row level security;
revoke all on public.cash_accounts, public.cash_transfers, public.cash_settings, public.cash_reviews,
  public.transactions from public, anon, authenticated;
grant select on public.cash_transfers, public.cash_reviews, public.transactions to authenticated;
create policy transfers_admin_read on public.cash_transfers for select to authenticated
  using (exists (select from public.profiles where id = (select auth.uid()) and role='admin'));
create policy reviews_admin_read on public.cash_reviews for select to authenticated
  using (exists (select from public.profiles where id = (select auth.uid()) and role='admin'));
drop policy transactions_admin_insert on public.transactions;
drop policy transactions_admin_update on public.transactions;

create function kara_cash.today() returns date language sql stable set search_path='' as $$
  select (now() at time zone 'Asia/Jakarta' - interval '6 hours')::date
$$;
create function kara_cash.staff(admin_only boolean default false) returns public.profiles
language plpgsql stable set search_path='' as $$
declare u public.profiles;
begin
  select * into u from public.profiles where id=auth.uid() and
    (role='admin' or (not admin_only and role='cashier'));
  if not found then raise insufficient_privilege; end if;
  return u;
end $$;
create function kara_cash.valid_amount(v numeric) returns boolean language sql immutable as $$
  select coalesce(v between 0 and 999999999999999 and trunc(v)=v,false)
$$;

-- Riwayat lama tidak punya pemegang. Saldo agregat tunai lama dialokasikan
-- ulang lewat selisih pembukaan, tanpa pernah menebak setoran historis.
create view kara_cash.ledger as
  select business_date, case when payment_method='qris' then 'gopay'
    when business_date >= (select starts_on from public.cash_settings) then 'cashier_cash'
    else 'business_cash' end account,
    total delta, 'sale' kind, order_number description, created_at, id
    from public.orders where status='completed'
  union all
  select business_date, coalesce(account_code,case payment_method when 'cash' then 'business_cash'
      when 'qris' then 'gopay' else 'bank' end),
    case transaction_type when 'income' then amount else -amount end, transaction_type, description, created_at,id
    from public.transactions where deleted_at is null
  union all
  select business_date, destination, amount, case when kind='transfer' then 'incoming' else kind end,
    coalesce(notes,source),coalesce(resolved_at,created_at),id from public.cash_transfers where status='confirmed'
  union all
  select business_date,source,-amount,'outgoing',coalesce(notes,destination),resolved_at,id
    from public.cash_transfers where status='confirmed' and kind='transfer';
create function kara_cash.balance(code text, d date) returns numeric language sql stable set search_path='' as $$
  select coalesce(sum(delta),0) from kara_cash.ledger where account=code and business_date<=d
$$;
-- Koreksi dan pembukuan mundur tidak boleh memakai uang yang sudah dipindahkan.
create function kara_cash.check_funds(code text, d date, debit numeric) returns void
language plpgsql stable set search_path='' as $$
begin
  if debit>0 and exists(
    select from (
      select business_date,sum(sum(delta)) over (order by business_date) balance
      from kara_cash.ledger where account=code group by business_date
    ) daily where business_date>=d and balance<debit
  ) then raise exception 'insufficient_cash'; end if;
  if debit>0 and kara_cash.balance(code,d)<debit then raise exception 'insufficient_cash'; end if;
end $$;
create function public.cash_balances(p_date date) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare u public.profiles := kara_cash.staff();
begin
  return (select jsonb_object_agg(a.code,coalesce(b.total,0)) from public.cash_accounts a
    left join (select account,sum(delta) total from kara_cash.ledger where business_date<=p_date group by account) b
    on b.account=a.code where u.role='admin' or (a.code='cashier_cash'
      and exists(select from public.cash_settings where starts_on<=p_date)));
end $$;

-- Satu toko: urutkan perubahan dari kedua perangkat admin dan pesanan.
create function kara_cash.guard(d date, drawer boolean) returns void language plpgsql set search_path='' as $$
begin
  perform pg_advisory_xact_lock(61224,1);
  if d is null or d>kara_cash.today() or not exists(select from public.cash_settings where starts_on<=d)
    then raise exception 'cash_not_initialized'; end if;
  if drawer and exists(select from public.daily_cash_records where business_date>=d and is_finalized)
    then raise exception 'business_day_closed'; end if;
end $$;
create or replace function public.guard_closed_business_day() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  perform pg_advisory_xact_lock(61224,1);
  if exists(select from public.cash_settings) then
    perform kara_cash.guard(new.business_date,true);
  elsif exists(select from public.daily_cash_records where business_date=new.business_date and is_finalized)
    then raise exception 'business_day_closed';
  end if;
  return new;
end $$;

create function public.configure_cash(p_minimum numeric, p_opening jsonb default null)
returns void language plpgsql security definer set search_path='' as $$
declare u public.profiles := kara_cash.staff(true); d date := kara_cash.today(); a text; v numeric;
begin
  perform pg_advisory_xact_lock(61224,1);
  if not kara_cash.valid_amount(p_minimum) then raise invalid_parameter_value; end if;
  if p_opening is null then
    update public.cash_settings set minimum=p_minimum,updated_by=u.id,updated_at=now();
    if not found then raise exception 'cash_not_initialized'; end if;
    return;
  end if;
  if exists(select from public.orders where business_date>=d or status='processing')
    or exists(select from public.transactions where business_date>=d and deleted_at is null)
    or exists(select from public.daily_cash_records where business_date>=d and is_finalized)
    then raise exception 'start_before_sales'; end if;
  insert into public.cash_settings(starts_on,minimum,initialized_by,updated_by) values(d,p_minimum,u.id,u.id);
  for a in select code from public.cash_accounts where active loop
    v := (p_opening->>a)::numeric;
    if not kara_cash.valid_amount(v) then raise invalid_parameter_value; end if;
    insert into public.cash_transfers(kind,destination,amount,status,business_date,created_by,actor,notes)
      values('opening',a,v-kara_cash.balance(a,d-1),'confirmed',d,u.id,coalesce(u.username,u.id::text),'Rekonsiliasi awal');
  end loop;
end $$;

create function public.post_cash_transaction(p_id uuid,p_type text,p_account text,p_amount numeric,
  p_description text,p_date date) returns public.transactions
language plpgsql security definer set search_path='' as $$
declare u public.profiles := kara_cash.staff(); t public.transactions; m text;
begin
  if u.role='cashier' and (p_type is distinct from 'expense' or p_account is distinct from 'cashier_cash'
      or p_date is distinct from kara_cash.today()) then raise insufficient_privilege; end if;
  perform kara_cash.guard(p_date,p_account='cashier_cash');
  select method into m from public.cash_accounts where code=p_account and active;
  if not found or not kara_cash.valid_amount(p_amount) or p_amount=0 or nullif(trim(p_description),'') is null
    then raise invalid_parameter_value; end if;
  if p_type<>'income' then perform kara_cash.check_funds(p_account,p_date,p_amount); end if;
  insert into public.transactions(id,transaction_type,amount,description,payment_method,account_code,
    transaction_date,business_date,created_by,actor,review_status)
    values(p_id,p_type,p_amount,trim(p_description),m,p_account,p_date,p_date,u.id,coalesce(u.username,u.id::text),
      case when u.role='cashier' then 'pending_verification' when p_type='expense' then 'verified' end)
    returning * into t;
  return t;
end $$;

create function public.review_cash_transaction(p_id uuid,p_action text,p_reason text,
  p_description text default null,p_category text default null,p_amount numeric default null,
  p_version timestamptz default null) returns public.transactions
language plpgsql security definer set search_path='' as $$
declare u public.profiles := kara_cash.staff(true); t public.transactions; result public.transactions;
begin
  perform pg_advisory_xact_lock(61224,1);
  select * into t from public.transactions where id=p_id and deleted_at is null and fee_for is null for update;
  if not found or t.updated_at is distinct from p_version then raise exception 'refresh_required'; end if;
  if p_action='cancelled' or p_amount is distinct from t.amount and p_amount is not null then
    perform kara_cash.guard(t.business_date,t.account_code='cashier_cash');
    if nullif(trim(p_reason),'') is null then raise exception 'reason_required'; end if;
  end if;
  if p_action='cancelled' then
    if t.transaction_type='income' then perform kara_cash.check_funds(t.account_code,t.business_date,t.amount); end if;
    update public.transactions set deleted_at=now(),cancelled_by=u.id,cancelled_reason=trim(p_reason)
      where id=p_id returning * into result;
  elsif p_action in ('verified','needs_correction') and t.transaction_type='expense' then
    if not kara_cash.valid_amount(p_amount) or p_amount=0 or nullif(trim(p_description),'') is null
      then raise invalid_parameter_value; end if;
    perform kara_cash.check_funds(t.account_code,t.business_date,p_amount-t.amount);
    if (p_action='needs_correction' or t.description<>trim(p_description)) and nullif(trim(p_reason),'') is null
      then raise exception 'reason_required'; end if;
    update public.transactions set description=trim(p_description),category=nullif(trim(p_category),''),
      amount=p_amount,review_status=p_action,reviewed_by=u.id,reviewed_at=now() where id=p_id returning * into result;
  else raise invalid_parameter_value; end if;
  insert into public.cash_reviews(transaction_id,reviewed_by,actor,reason,previous_data,new_data)
    values(p_id,u.id,coalesce(u.username,u.id::text),nullif(trim(p_reason),''),to_jsonb(t),to_jsonb(result));
  return result;
end $$;

create function kara_cash.confirm_transfer(t public.cash_transfers) returns void language plpgsql set search_path='' as $$
begin
  perform kara_cash.check_funds(t.source,t.business_date,t.amount+t.fee);
  update public.cash_transfers set status='confirmed',resolved_by=auth.uid(),resolved_at=now() where id=t.id;
  if t.fee>0 then
    insert into public.transactions(transaction_type,amount,description,payment_method,account_code,
      transaction_date,business_date,created_by,actor,fee_for,review_status)
      select 'expense',t.fee,'Biaya admin transfer',method,t.source,t.business_date,t.business_date,
        t.created_by,t.actor,t.id,'verified' from public.cash_accounts where code=t.source;
  end if;
end $$;

create function public.request_cash_transfer(p_id uuid,p_source text,p_destination text,p_amount numeric,
  p_fee numeric,p_recipient uuid,p_notes text) returns void
language plpgsql security definer set search_path='' as $$
declare u public.profiles := kara_cash.staff(); t public.cash_transfers; receiver public.profiles;
  involves_cashier boolean := 'cashier_cash' in (p_source,p_destination);
begin
  perform kara_cash.guard(kara_cash.today(),involves_cashier);
  if not kara_cash.valid_amount(p_amount) or p_amount=0 or not kara_cash.valid_amount(p_fee)
    or (select count(*) from public.cash_accounts where active and code in (p_source,p_destination))<>2
    then raise invalid_parameter_value; end if;
  if u.role='cashier' and p_source<>'cashier_cash' then raise insufficient_privilege; end if;
  if involves_cashier then
    select * into receiver from public.profiles where id=p_recipient and id<>u.id
      and role=case when p_destination='cashier_cash' then 'cashier' else 'admin' end;
    if not found then raise exception 'invalid_recipient'; end if;
  end if;
  if kara_cash.balance(p_source,kara_cash.today())<p_amount+p_fee then raise exception 'insufficient_cash'; end if;
  insert into public.cash_transfers(id,source,destination,amount,fee,status,business_date,notes,
    created_by,actor,recipient_id,recipient)
  values(p_id,p_source,p_destination,p_amount,p_fee,'pending',kara_cash.today(),nullif(trim(p_notes),''),
    u.id,coalesce(u.username,u.id::text),receiver.id,coalesce(receiver.username,receiver.id::text)) returning * into t;
  if not involves_cashier then perform kara_cash.confirm_transfer(t); end if;
end $$;

create function public.resolve_cash_transfer(p_id uuid,p_action text) returns void
language plpgsql security definer set search_path='' as $$
declare u public.profiles := kara_cash.staff(); t public.cash_transfers;
begin
  perform pg_advisory_xact_lock(61224,1);
  select * into t from public.cash_transfers where id=p_id and status='pending' for update;
  if not found then raise exception 'refresh_required'; end if;
  perform kara_cash.guard(t.business_date,true);
  if (p_action='cancelled' and u.id=t.created_by) or (p_action='rejected' and u.id=t.recipient_id) then
    update public.cash_transfers set status=p_action,resolved_by=u.id,resolved_at=now() where id=t.id;
  elsif p_action='confirmed' and u.id=t.recipient_id then
    perform kara_cash.confirm_transfer(t);
  else raise insufficient_privilege; end if;
end $$;

-- Pertahankan ringkasan produk dan snapshot lama tanpa membuka RPC lama.
alter function public.get_cashier_daily_summary(date) set schema kara_cash;
alter function public.finalize_daily_cash(date,numeric,numeric,numeric,text) set schema kara_cash;
revoke all on all functions in schema kara_cash from public, anon, authenticated;
create function public.get_cashier_daily_summary(p_date date) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare base jsonb := kara_cash.get_cashier_daily_summary(p_date); first_day date; opening numeric;
  events jsonb; change numeric; closed public.daily_cash_records;
begin
  select starts_on into first_day from public.cash_settings;
  if first_day is null or p_date<first_day then return base || jsonb_build_object('rolling',false); end if;
  select * into closed from public.daily_cash_records where business_date=p_date and is_finalized;
  opening := kara_cash.balance('cashier_cash',p_date-1) + coalesce((select amount from public.cash_transfers
    where kind='opening' and destination='cashier_cash' and business_date=p_date),0);
  select jsonb_object_agg(kind,total),sum(total) into events,change from
    (select kind,sum(delta) total from kara_cash.ledger where business_date=p_date
      and account='cashier_cash' and kind not in ('opening','variance') group by kind) moves;
  return base || jsonb_build_object('rolling',true,'opening_cash',coalesce(closed.opening_cash,opening),
    'expected_cash',coalesce(closed.closing_cash_expected,opening+coalesce(change,0)),
    'actual',closed.closing_cash_actual,'events',coalesce(events,'{}'::jsonb),
    'pending',exists(select from public.cash_transfers where business_date=p_date and status='pending'),
    'previous_unclosed',exists(
      select from (select business_date from public.orders union
        select business_date from kara_cash.ledger where account='cashier_cash' and kind<>'opening' union
        select business_date from public.cash_transfers where status='pending') a
      where business_date>=first_day and business_date<p_date and not exists(
        select from public.daily_cash_records r where r.business_date=a.business_date and is_finalized)));
end $$;

create function public.finalize_daily_cash(p_date date,p_actual numeric,p_expected numeric,p_notes text)
returns void language plpgsql security definer set search_path='' as $$
declare u public.profiles := kara_cash.staff(); s jsonb; diff numeric := p_actual-p_expected;
begin
  perform kara_cash.guard(p_date,true);
  if not kara_cash.valid_amount(p_actual) then raise invalid_parameter_value; end if;
  s := public.get_cashier_daily_summary(p_date);
  if (s->>'expected_cash')::numeric is distinct from p_expected or (s->>'processing_count')::int>0
    or (s->>'pending')::boolean or (s->>'previous_unclosed')::boolean then raise exception 'refresh_required'; end if;
  if diff<>0 then
    if nullif(trim(p_notes),'') is null then raise exception 'reason_required'; end if;
    insert into public.cash_transfers(kind,destination,amount,status,business_date,created_by,actor,notes)
      values('variance','cashier_cash',diff,'confirmed',p_date,u.id,coalesce(u.username,u.id::text),trim(p_notes));
  end if;
  insert into public.daily_cash_records(business_date,opening_cash,closing_cash_actual,closing_cash_expected,
    cash_variance,rolling,float_cash,is_finalized,finalized_at,finalized_by,finalized_name,notes)
    values(p_date,(s->>'opening_cash')::numeric,p_actual,p_expected,diff,true,p_actual,true,now(),
      u.id,coalesce(u.username,u.id::text),nullif(trim(p_notes),''))
    on conflict (business_date) do update set opening_cash=excluded.opening_cash,closing_cash_actual=p_actual,
      closing_cash_expected=p_expected,cash_variance=diff,rolling=true,float_cash=p_actual,cash_deposited=null,
      is_finalized=true,finalized_at=now(),finalized_by=u.id,finalized_name=excluded.finalized_name,notes=excluded.notes;
end $$;

-- Riwayat terbatas untuk kasir, termasuk serah terima tertunda dari bulan sebelumnya.
create function public.cash_dashboard(p_from date,p_to date) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare u public.profiles := kara_cash.staff(); cfg public.cash_settings;
begin
  select * into cfg from public.cash_settings;
  if p_from is null or p_to is null or p_to-p_from not between 0 and 31 then raise invalid_parameter_value; end if;
  return jsonb_build_object('starts_on',cfg.starts_on,'minimum',coalesce(cfg.minimum,100000),
    'balances',public.cash_balances(kara_cash.today()),'user_id',u.id,
    'today_closed',exists(select from public.daily_cash_records where business_date=kara_cash.today() and is_finalized),
    'staff',(select jsonb_agg(jsonb_build_object('id',id,'name',coalesce(username,id::text),'role',role))
      from public.profiles where id<>u.id and (u.role='admin' or role='admin')),
    'transfers',(select jsonb_agg(to_jsonb(t) order by created_at desc) from public.cash_transfers t
      where (business_date between p_from and p_to or status='pending')
        and (u.role='admin' or u.id in (created_by,recipient_id))),
    'expenses',(select jsonb_agg(to_jsonb(t) order by created_at desc) from public.transactions t
      where transaction_type='expense' and review_status is not null and
        (business_date between p_from and p_to or (review_status<>'verified' and deleted_at is null))
        and (u.role='admin' or created_by=u.id)),
    'history',(select jsonb_agg(to_jsonb(h) order by business_date desc,created_at desc) from (
      select business_date,account,kind,case when kind='sale' then 'Penjualan' else description end description,sum(delta) as amount,max(created_at) created_at
      from kara_cash.ledger where business_date between greatest(p_from,cfg.starts_on) and p_to
        and cfg.starts_on is not null and (u.role='admin' or account='cashier_cash')
      group by business_date,account,kind,case when kind='sale' then 'Penjualan' else description end,case when kind<>'sale' then id end
    ) h),
    'closings',(select jsonb_agg(to_jsonb(r) order by business_date desc) from public.daily_cash_records r
      where business_date between p_from and p_to and is_finalized and (u.role='admin' or rolling)));
end $$;
do $$
declare f regprocedure;
begin
  for f in select oid::regprocedure from pg_proc where pronamespace='public'::regnamespace and proname in
    ('cash_balances','configure_cash','post_cash_transaction','review_cash_transaction',
     'request_cash_transfer','resolve_cash_transfer','get_cashier_daily_summary','finalize_daily_cash','cash_dashboard')
  loop
    execute format('revoke all on function %s from public, anon, authenticated',f);
    execute format('grant execute on function %s to authenticated',f);
  end loop;
end $$;
commit;
