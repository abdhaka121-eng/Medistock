-- Secure server-side login throttling for MediStock's custom mobile login.
-- Phone Auth, SMS, and OTP are not used.
create table if not exists public.mobile_login_attempts (
  phone_hash text primary key,
  attempts integer not null default 0,
  window_started_at timestamptz not null default now(),
  blocked_until timestamptz
);

alter table public.mobile_login_attempts enable row level security;

-- Backfill the existing Super Admin and other existing phone-auth accounts.
-- Preserve already-entered profile phone values.
update public.profiles p
set phone = case
  when u.phone like '01%' then '+88' || u.phone
  when u.phone like '8801%' then '+' || u.phone
  else u.phone
end
from auth.users u
where u.id = p.id
  and (p.phone is null or p.phone = '')
  and u.phone is not null
  and u.phone <> '';

create or replace function public.consume_mobile_login_attempt(p_phone_hash text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_attempt public.mobile_login_attempts%rowtype;
begin
  insert into public.mobile_login_attempts(phone_hash, attempts, window_started_at)
  values (p_phone_hash, 1, now())
  on conflict (phone_hash) do update
  set
    attempts = case
      when public.mobile_login_attempts.window_started_at < now() - interval '15 minutes'
        then 1
      else public.mobile_login_attempts.attempts + 1
    end,
    window_started_at = case
      when public.mobile_login_attempts.window_started_at < now() - interval '15 minutes'
        then now()
      else public.mobile_login_attempts.window_started_at
    end,
    blocked_until = case
      when public.mobile_login_attempts.blocked_until > now()
        then public.mobile_login_attempts.blocked_until
      when public.mobile_login_attempts.window_started_at < now() - interval '15 minutes'
        then null
      when public.mobile_login_attempts.attempts >= 5
        then now() + interval '15 minutes'
      else public.mobile_login_attempts.blocked_until
    end
  returning * into v_attempt;

  return v_attempt.attempts <= 5
    and (v_attempt.blocked_until is null or v_attempt.blocked_until <= now());
end;
$$;

revoke all on table public.mobile_login_attempts from anon, authenticated;
revoke all on function public.consume_mobile_login_attempt(text) from public, anon, authenticated;
grant execute on function public.consume_mobile_login_attempt(text) to service_role;
