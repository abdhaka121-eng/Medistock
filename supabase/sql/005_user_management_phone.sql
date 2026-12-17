-- MediStock user management: store the login mobile number in the profile.
-- Additive migration; does not change existing login/session records.
alter table public.profiles
  add column if not exists phone text;

create unique index if not exists profiles_phone_unique_idx
  on public.profiles (phone)
  where phone is not null and phone <> '';

comment on column public.profiles.phone is
  'Normalized mobile number used for the user login account.';
