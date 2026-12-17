-- Optional, visitor-requested company profile details for pharmaceutical companies.
create table if not exists public.pharma_company_profiles (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null unique references public.pharma_companies(id) on delete cascade,
  overview text,
  founded_year integer,
  headquarters text,
  website text,
  contact_info text,
  product_categories text[] not null default '{}',
  product_counts text,
  catalog_url text,
  source_name text,
  source_url text,
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists pharma_company_profiles_published_idx
  on public.pharma_company_profiles (is_published, company_id);

alter table public.pharma_company_profiles enable row level security;

grant select on public.pharma_company_profiles to anon;
grant select, insert, update, delete on public.pharma_company_profiles to authenticated;
grant all on public.pharma_company_profiles to service_role;

drop policy if exists "Public can read published pharmaceutical company profiles"
  on public.pharma_company_profiles;
create policy "Public can read published pharmaceutical company profiles"
  on public.pharma_company_profiles
  for select to anon, authenticated
  using (
    is_published = true
    and exists (
      select 1 from public.pharma_companies c
      where c.id = company_id and c.is_active = true
    )
  );

drop policy if exists "Admins can manage pharmaceutical company profiles"
  on public.pharma_company_profiles;
create policy "Admins can manage pharmaceutical company profiles"
  on public.pharma_company_profiles
  for all to authenticated
  using (
    exists (
      select 1 from public.profiles p
      where p.id = (select auth.uid())
        and p.is_active = true
        and lower(p.role) in ('admin', 'super_admin')
    )
  )
  with check (
    exists (
      select 1 from public.profiles p
      where p.id = (select auth.uid())
        and p.is_active = true
        and lower(p.role) in ('admin', 'super_admin')
    )
  );
