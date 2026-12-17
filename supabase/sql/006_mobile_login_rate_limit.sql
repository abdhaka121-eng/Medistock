-- Secure server-side login throttling for MediStock's custom mobile login.
-- Phone Auth, SMS, and OTP are not used.
create table if not exists public.mobile_login_attempts (
  phone_hash text primary key,
  attempts integer not null default 0,
  window_started_at timestamptz not null default now(),
  blocked_until timestamptz
);

alter table public.mobile_login_attempts enable row level security;

create or replace function public.consume_mobile_login_attempt(p_phone_hash text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_attempt public.mobile_login_attempts%rowtype;
begin
  select * into v_attempt
  from public.mobile_login_attempts
  where phone_hash = p_phone_hash
  for update;

  if not found then
    insert into public.mobile_login_attempts(phone_hash, attempts, window_started_at)
    values (p_phone_hash, 1, now());
    return true;
  end if;

  if v_attempt.blocked_until is not null and v_attempt.blocked_until > now() then
    return false;
  end if;

  if v_attempt.window_started_at < now() - interval '15 minutes' then
    update public.mobile_login_attempts
    set attempts = 1, window_started_at = now(), blocked_until = null
    where phone_hash = p_phone_hash;
    return true;
  end if;

  if v_attempt.attempts >= 5 then
    update public.mobile_login_attempts
    set blocked_until = now() + interval '15 minutes'
    where phone_hash = p_phone_hash;
    return false;
  end if;

  update public.mobile_login_attempts
  set attempts = attempts + 1
  where phone_hash = p_phone_hash;

  return true;
end;
$$;

revoke all on table public.mobile_login_attempts from anon, authenticated;
revoke all on function public.consume_mobile_login_attempt(text) from public, anon, authenticated;
grant execute on function public.consume_mobile_login_attempt(text) to service_role;
