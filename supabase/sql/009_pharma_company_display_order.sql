-- Editable ordering for the public pharmaceutical company directory.
alter table public.pharma_companies
  add column if not exists display_order integer not null default 1000;

with ranked as (
  select id, row_number() over (order by name asc) as rn
  from public.pharma_companies
)
update public.pharma_companies p
set display_order = ranked.rn
from ranked
where p.id = ranked.id
  and p.display_order = 1000;

create index if not exists pharma_companies_display_order_idx
  on public.pharma_companies (display_order, name);

drop policy if exists "Public can read active pharma company directory"
  on public.pharma_companies;

create policy "Public can read active pharma company directory"
  on public.pharma_companies
  for select
  to anon, authenticated
  using (is_active = true);
