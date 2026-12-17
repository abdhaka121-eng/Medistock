-- Allow active admins to view all user profiles in MediStock.
-- Users can still read their own profile through profiles_select_own.
drop policy if exists "profiles_select_admin_all" on public.profiles;
create policy "profiles_select_admin_all"
on public.profiles
for select
to authenticated
using (public.medi_is_admin());
