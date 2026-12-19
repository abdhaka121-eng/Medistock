-- Public visitors may read only verified active catalogue rows via RLS.
-- They must never be able to add, edit, or delete medicine catalogue records.
revoke insert, update, delete, truncate, references, trigger
  on table public.medicine_master from anon;
grant select on table public.medicine_master to anon;
