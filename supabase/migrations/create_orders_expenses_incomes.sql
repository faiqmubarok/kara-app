-- Orders table
create table orders (
  id uuid default gen_random_uuid() primary key,
  order_number text not null,
  cashier_id uuid references auth.users,
  cashier_name text,
  customer_name text,
  table_number text,
  status text not null default 'processing'
    check (status in ('processing', 'completed', 'cancelled')),
  items jsonb not null default '[]',
  subtotal numeric not null,
  discount_amount numeric default 0,
  promo_id uuid,
  promo_name text,
  total numeric not null,
  payment_method text not null default 'cash'
    check (payment_method in ('cash', 'qris')),
  cash_tendered numeric,
  change_amount numeric,
  notes text,
  created_at timestamptz default now(),
  completed_at timestamptz,
  cancelled_at timestamptz
);

-- Expenses table
create table expenses (
  id uuid default gen_random_uuid() primary key,
  cashier_id uuid references auth.users,
  amount numeric not null check (amount > 0),
  description text not null,
  expense_date date not null,
  created_at timestamptz default now()
);

-- Incomes table (non-sales)
create table incomes (
  id uuid default gen_random_uuid() primary key,
  cashier_id uuid references auth.users,
  amount numeric not null check (amount > 0),
  description text not null,
  income_date date not null,
  created_at timestamptz default now()
);

-- RLS: semua authenticated bisa baca
alter table orders enable row level security;
alter table expenses enable row level security;
alter table incomes enable row level security;

create policy "read orders" on orders for select to authenticated using (true);
create policy "insert orders" on orders for insert to authenticated with check (true);
create policy "update orders" on orders for update to authenticated using (true);

create policy "read expenses" on expenses for select to authenticated using (true);
create policy "write expenses" on expenses for all to authenticated using (true);

create policy "read incomes" on incomes for select to authenticated using (true);
create policy "write incomes" on incomes for all to authenticated using (true);
