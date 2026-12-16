-- MediStock: allow each authenticated user to read only their own profile.
-- Required by the app to verify the signed-in user's role and active status.
drop policy if exists "profiles_select_own" on public.profiles;
create policy "profiles_select_own"
on public.profiles
for select
to authenticated
using (id = auth.uid());
