-- Restrict the public company directory to verified manufacturers.
-- Keep the authenticated Admin policies unchanged.
drop policy if exists "Public can read active pharma company directory"
  on public.pharma_companies;

-- The earlier verified-manufacturer policy remains the only anon SELECT policy
-- for pharma_companies and requires an active, verified company with at least
-- one active, verified medicine record.

drop policy if exists "Public can read published pharmaceutical company profiles"
  on public.pharma_company_profiles;

create policy "Public can read published verified pharmaceutical company profiles"
  on public.pharma_company_profiles
  for select
  to anon
  using (
    is_published = true
    and exists (
      select 1
      from public.pharma_companies c
      where c.id = company_id
        and c.is_active = true
        and c.verified_at is not null
        and exists (
          select 1
          from public.medicine_master mm
          where mm.company_id = c.id
            and mm.is_active = true
            and mm.data_status = 'verified'
            and mm.verified_at is not null
        )
    )
  );
