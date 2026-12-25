-- Sesudah 20261225_cash_movements.sql. Tidak mengubah riwayat atau saldo.
begin;
set local lock_timeout = '5s';
select pg_advisory_xact_lock(61224,1);

-- Satu snapshot untuk semua filter. Kasir hanya mendapat sisi Kas Kasir.
create function public.monthly_cash_movements(p_month date) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare
  u public.profiles := kara_cash.staff();
  first_day date := date_trunc('month',p_month::timestamp)::date;
  today date := kara_cash.today();
  history jsonb;
begin
  if p_month is null or not isfinite(p_month) or first_day>today then
    raise invalid_parameter_value;
  end if;
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
    'business_date',l.business_date,'created_at',l.created_at,'account',l.account,
    'amount',l.delta,'destination',x.destination,
    'description',case
      when l.kind='sale' then 'Penjualan '||l.description
      when x.id is not null then 'Pindah Kas'
      when u.role='cashier' and l.kind='owner_withdrawal' then 'Penarikan owner'
      when u.role='cashier' and l.kind='income' then 'Pemasukan'
      else l.description end,
    'transaction',to_jsonb(t)
  )) order by l.business_date desc,l.created_at desc,l.id desc,l.kind),'[]'::jsonb)
  into history
  from kara_cash.ledger l
  left join public.cash_transfers x on u.role='admin' and l.kind='outgoing' and x.id=l.id
  left join public.transactions t on l.kind in ('expense','income','owner_withdrawal')
    and t.id=l.id and (u.role='admin' or
      (l.kind='expense' and t.created_by=u.id and t.fee_for is null))
  where l.business_date>=first_day and l.business_date<first_day+interval '1 month'
    and l.business_date<=today and case when u.role='admin' then l.kind<>'incoming'
      else l.account='cashier_cash' end;
  return jsonb_build_object('balances',public.cash_balances(today),
    'opening',public.cash_balances(first_day-1),'history',history);
end $$;

create function kara_cash.valid_category(kind text, category text) returns boolean
language sql immutable set search_path='' as $$
  select case kind
    when 'income' then category in ('Modal','Sponsor','Kerja Sama','Pendapatan Lain')
    when 'expense' then category in ('Bahan Baku','Sewa Tempat','Listrik','Gaji','Internet',
      'Gas','Operasional','Biaya Admin','Lainnya','Pembelian Aset','Pajak')
    else false end
$$;

-- Pertahankan validasi saldo, hak akses, dan audit dari RPC sebelumnya.
alter function public.post_cash_transaction(uuid,text,text,numeric,text,date) set schema kara_cash;
alter function public.review_cash_transaction(uuid,text,text,text,text,numeric,timestamptz) set schema kara_cash;
revoke all on function kara_cash.valid_category(text,text),
  kara_cash.post_cash_transaction(uuid,text,text,numeric,text,date),
  kara_cash.review_cash_transaction(uuid,text,text,text,text,numeric,timestamptz)
  from public,anon,authenticated;

create function public.post_cash_transaction(p_id uuid,p_type text,p_account text,p_amount numeric,
  p_description text,p_date date,p_category text default null) returns public.transactions
language plpgsql security definer set search_path='' as $$
declare u public.profiles := kara_cash.staff(); t public.transactions;
begin
  if u.role='admin' and p_type in ('income','expense') then
    if kara_cash.valid_category(p_type,p_category) is not true then raise invalid_parameter_value; end if;
  elsif p_category is not null then
    raise invalid_parameter_value;
  end if;
  t:=kara_cash.post_cash_transaction(p_id,p_type,p_account,p_amount,p_description,p_date);
  if p_category is not null then
    update public.transactions set category=p_category where id=t.id returning * into t;
  end if;
  return t;
end $$;

create function public.review_cash_transaction(p_id uuid,p_action text,p_reason text,
  p_description text default null,p_category text default null,p_amount numeric default null,
  p_version timestamptz default null) returns public.transactions
language plpgsql security definer set search_path='' as $$
declare u public.profiles := kara_cash.staff(true); t public.transactions; result public.transactions;
begin
  if p_action='classified' then
    perform pg_advisory_xact_lock(61224,1);
    select * into t from public.transactions where id=p_id and deleted_at is null
      and transaction_type='income' for update;
    if not found or t.updated_at is distinct from p_version then raise exception 'refresh_required'; end if;
    if kara_cash.valid_category('income',p_category) is not true then raise invalid_parameter_value; end if;
    update public.transactions set category=p_category where id=p_id returning * into result;
    insert into public.cash_reviews(transaction_id,reviewed_by,actor,reason,previous_data,new_data)
      values(p_id,u.id,coalesce(u.username,u.id::text),'Kategori pemasukan',to_jsonb(t),to_jsonb(result));
    return result;
  end if;
  if p_action in ('verified','needs_correction') and
      kara_cash.valid_category('expense',p_category) is not true then raise invalid_parameter_value; end if;
  return kara_cash.review_cash_transaction(p_id,p_action,p_reason,p_description,p_category,p_amount,p_version);
end $$;

revoke all on function public.monthly_cash_movements(date),
  public.post_cash_transaction(uuid,text,text,numeric,text,date,text),
  public.review_cash_transaction(uuid,text,text,text,text,numeric,timestamptz) from public,anon;
grant execute on function public.monthly_cash_movements(date),
  public.post_cash_transaction(uuid,text,text,numeric,text,date,text),
  public.review_cash_transaction(uuid,text,text,text,text,numeric,timestamptz) to authenticated;
notify pgrst, 'reload schema';
commit;
