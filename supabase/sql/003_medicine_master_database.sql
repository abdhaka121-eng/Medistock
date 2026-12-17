-- MediStock: Medicine Master Database
-- Creates a stock-independent reference catalogue.
-- Existing medicines, batches, stock and login tables are not modified.

create table if not exists public.pharma_companies (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  dgda_manufacturer_id text,
  manufacturer_license text,
  source_name text,
  source_url text,
  verified_at timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists pharma_companies_name_lower_uidx
  on public.pharma_companies (lower(name));

create table if not exists public.medicine_master (
  id uuid primary key default gen_random_uuid(),
  company_id uuid references public.pharma_companies(id) on delete restrict,
  brand_name text not null,
  generic_name text,
  strength text,
  dosage_form text,
  registration_number text,
  barcode text,
  pack_label text,
  units_per_pack numeric(14,3),
  unit_mrp numeric(14,4),
  pack_mrp numeric(14,2),
  description text,
  therapeutic_system text not null default 'allopathic',
  use_for text,
  source_name text,
  source_url text,
  source_updated_at timestamptz,
  verified_at timestamptz,
  data_status text not null default 'pending'
    check (data_status in ('pending','verified','needs_review')),
  linked_medicine_id uuid references public.medicines(id) on delete set null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists medicine_master_brand_lower_idx
  on public.medicine_master (lower(brand_name));
create index if not exists medicine_master_generic_lower_idx
  on public.medicine_master (lower(generic_name));
create index if not exists medicine_master_company_idx
  on public.medicine_master (company_id);
create index if not exists medicine_master_registration_idx
  on public.medicine_master (registration_number);
create index if not exists medicine_master_linked_medicine_idx
  on public.medicine_master (linked_medicine_id);

alter table public.pharma_companies enable row level security;
alter table public.medicine_master enable row level security;

drop policy if exists "Authenticated users can read pharma companies"
  on public.pharma_companies;
create policy "Authenticated users can read pharma companies"
  on public.pharma_companies for select
  to authenticated using (true);

drop policy if exists "Authenticated users can read medicine master"
  on public.medicine_master;
create policy "Authenticated users can read medicine master"
  on public.medicine_master for select
  to authenticated using (true);

-- Only users whose profiles.role is admin can maintain the reference catalogue.
create or replace function public.medi_is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid()
      and lower(coalesce(role, '')) = 'admin'
      and is_active = true
  );
$$;

drop policy if exists "Admins manage pharma companies" on public.pharma_companies;
create policy "Admins manage pharma companies"
  on public.pharma_companies for all
  to authenticated
  using (public.medi_is_admin())
  with check (public.medi_is_admin());

drop policy if exists "Admins manage medicine master" on public.medicine_master;
create policy "Admins manage medicine master"
  on public.medicine_master for all
  to authenticated
  using (public.medi_is_admin())
  with check (public.medi_is_admin());

grant select on public.pharma_companies, public.medicine_master to authenticated;
grant insert, update, delete on public.pharma_companies, public.medicine_master to authenticated;

comment on table public.pharma_companies is
  'Reference list of pharmaceutical manufacturers; independent of current stock.';
comment on table public.medicine_master is
  'Reference medicine catalogue with generic, strength, dosage form and source-stated MRP; not stock.';
