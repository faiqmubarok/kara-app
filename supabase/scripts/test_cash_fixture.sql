-- Khusus psql lokal dalam database uji kosong.
\set ON_ERROR_STOP on
begin;
do $$
begin
  if exists(select from pg_namespace where nspname in ('auth','storage')) then
    raise exception 'Gunakan database uji kosong, bukan Supabase.';
  end if;
  if not exists(select from pg_roles where rolname='anon') then create role anon; end if;
  if not exists(select from pg_roles where rolname='authenticated') then create role authenticated; end if;
  if not exists(select from pg_roles where rolname='service_role') then create role service_role; end if;
end $$;
create schema auth;
create schema storage;
create table auth.users(id uuid primary key);
create function auth.uid() returns uuid language sql stable as $$select current_setting('request.jwt.claim.sub',true)::uuid$$;
grant usage on schema auth,storage to authenticated;
create table public.profiles (id uuid primary key, role text, username text, created_at timestamptz default now());
grant select on public.profiles to authenticated;
create table storage.buckets(id text,name text,public boolean,file_size_limit int,allowed_mime_types text[]);
create table storage.objects(bucket_id text,name text, owner_id text default auth.uid()::text);
alter table storage.objects enable row level security;
grant insert, select on storage.objects to authenticated;
create table products(id uuid primary key,name text,description text,price numeric,cost_price numeric,image_url text,
  category_id uuid,created_at timestamptz,deleted_at timestamptz,variant_groups jsonb,add_ons jsonb);
grant select on products to authenticated;
create policy product_read on public.products for select using(true);
commit;
\ir ../migrations/create_orders_expenses_incomes.sql
\ir ../migrations/create_transactions_table.sql
\ir ../migrations/add_business_date_to_orders.sql
\ir ../migrations/create_daily_cash_records.sql
\ir ../migrations/20261217_cashier_operations.sql
\ir ../migrations/20261224_cash_accounts.sql
\ir ../migrations/20261224_expense_receipts.sql
\ir ../migrations/20261224_pos_access.sql
-- Uji jalur lama sebelum upgrade, lalu jalur baru setelah upgrade.
\ir test_cash_accounts.sql
\ir ../migrations/20261225_cash_movements.sql
\ir ../migrations/20261226_monthly_finance.sql
\ir verify_cash_accounts.sql
\ir test_cash_movements.sql
