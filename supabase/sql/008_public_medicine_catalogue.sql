-- Public read-only access for the MediStock medicine information website.
-- Only active medicine records explicitly reviewed and verified by an Admin are public.
-- No public INSERT, UPDATE, or DELETE permissions are granted.

drop policy if exists "Public can read verified active medicine catalogue"
  on public.medicine_master;

create policy "Public can read verified active medicine catalogue"
  on public.medicine_master
  for select
  to anon
  using (
    is_active = true
    and data_status = 'verified'
    and verified_at is not null
  );

drop policy if exists "Public can read verified active medicine manufacturers"
  on public.pharma_companies;

create policy "Public can read verified active medicine manufacturers"
  on public.pharma_companies
  for select
  to anon
  using (
    is_active = true
    and verified_at is not null
    and exists (
      select 1
      from public.medicine_master as mm
      where mm.company_id = pharma_companies.id
        and mm.is_active = true
        and mm.data_status = 'verified'
        and mm.verified_at is not null
    )
  );

grant select on public.medicine_master to anon;
grant select on public.pharma_companies to anon;
