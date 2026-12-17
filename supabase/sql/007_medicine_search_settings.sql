-- MediStock configurable medicine search settings.
-- Admin and Super Admin can edit the unified medicine search behaviour.

alter table public.app_settings enable row level security;

drop policy if exists "Authenticated users read app settings" on public.app_settings;
create policy "Authenticated users read app settings"
on public.app_settings for select to authenticated using (true);

drop policy if exists "Admins manage app settings" on public.app_settings;
create policy "Admins manage app settings"
on public.app_settings for all to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.is_active = true
      and lower(coalesce(p.role, '')) in ('admin', 'super_admin')
  )
)
with check (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.is_active = true
      and lower(coalesce(p.role, '')) in ('admin', 'super_admin')
  )
);

grant select on public.app_settings to authenticated;
grant insert, update, delete on public.app_settings to authenticated;

insert into public.app_settings (setting_key, setting_value)
values (
  'medicine_search',
  '{
    "defaultMode": "default",
    "brandEnabled": true,
    "genericEnabled": true,
    "indicationEnabled": true,
    "brandLabel": "Brand",
    "genericLabel": "Generic",
    "indicationLabel": "Indication",
    "defaultLabel": "Default",
    "hintText": "ওষুধের English নাম অথবা Generic নাম লিখুন",
    "minCharacters": 1,
    "suggestionLimit": 12,
    "debounceMilliseconds": 250
  }'::jsonb
)
on conflict (setting_key) do nothing;
