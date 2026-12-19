-- Admin-controlled visibility for the public pharmaceutical company directory.
alter table public.pharma_companies
  add column if not exists is_public boolean not null default true;

drop policy if exists "Public can read active pharma company directory"
  on public.pharma_companies;

create policy "Public can read active verified visible pharma companies"
  on public.pharma_companies
  for select
  to anon
  using (
    is_active = true
    and is_public = true
    and verified_at is not null
    and exists (
      select 1
      from public.medicine_master mm
      where mm.company_id = pharma_companies.id
        and mm.is_active = true
        and mm.data_status = 'verified'
        and mm.verified_at is not null
    )
  );

grant select on public.pharma_companies to anon;
