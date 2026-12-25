-- Sesudah 20261224_cash_accounts.sql. Bucket baru, tanpa versioning.
begin;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
  values('expense-receipts','expense-receipts',false,200000,array['image/jpeg']);
create table public.expense_receipts(
  transaction_id uuid primary key references public.transactions,
  path text unique not null, uploaded_by uuid not null references auth.users,
  uploaded_at timestamptz not null default now(),
  expires_at timestamptz not null default now()+interval '2160 hours',
  removed_at timestamptz, attempts integer not null default 0, last_error text, last_attempt timestamptz
);
create index receipts_expiry on public.expense_receipts(expires_at) where removed_at is null;
alter table public.expense_receipts enable row level security;
revoke all on public.expense_receipts from public,anon,authenticated;
grant select on public.expense_receipts to authenticated;
grant select,update on public.expense_receipts to service_role;
create policy receipt_metadata on public.expense_receipts for select to authenticated
  using (uploaded_by=auth.uid() or exists(select from public.profiles where id=auth.uid() and role='admin'));

create function kara_cash.can_attach(object_path text, uploader text) returns boolean
language sql stable set search_path='' as $$
  select exists(select from public.transactions t where object_path=t.id::text||'.jpg'
    and t.transaction_type='expense' and t.created_by::text=uploader and t.deleted_at is null and t.fee_for is null
    and t.account_code is not null and not exists(select from public.expense_receipts r where r.transaction_id=t.id))
$$;
create function public.can_attach_receipt(object_path text) returns boolean
language sql stable security definer set search_path='' as $$
  select kara_cash.can_attach(object_path,auth.uid()::text)
$$;
revoke all on function public.can_attach_receipt(text) from public,anon;
grant execute on function public.can_attach_receipt(text) to authenticated;
create policy receipt_upload on storage.objects for insert to authenticated
  with check (bucket_id='expense-receipts' and public.can_attach_receipt(name));
create policy receipt_download on storage.objects for select to authenticated
  using (bucket_id='expense-receipts' and exists(select from public.expense_receipts r
    where r.path=name and r.removed_at is null and r.expires_at>now()));

-- Metadata ikut transaksi insert sehingga tidak ada foto terunggah tanpa jadwal hapus.
create function kara_cash.record_receipt() returns trigger language plpgsql security definer set search_path='' as $$
begin
  if not kara_cash.can_attach(new.name,new.owner_id) then raise insufficient_privilege; end if;
  insert into public.expense_receipts(transaction_id,path,uploaded_by)
    values(split_part(new.name,'.',1)::uuid,new.name,new.owner_id::uuid);
  return new;
end $$;
create trigger kara_receipt_metadata after insert on storage.objects
  for each row when (new.bucket_id='expense-receipts') execute function kara_cash.record_receipt();
commit;
