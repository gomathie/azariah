-- Usernames for sign-in (ADR-019; owner, 2026-12-19): a person with an email may choose a username
-- at sign-up or later in Profile, and then sign in with it or with the email. Free for every shop.
-- The three tables are closed to the API; only SECURITY DEFINER functions reach them.
-- The unique constraint on usernames is what settles two people claiming the same name at once.

create table public.usernames (
  user_id uuid primary key references auth.users (id) on delete cascade,
  username text not null unique
    check (username = lower(username) and username ~ '^[a-z][a-z0-9._]{2,19}$'),
  created_at timestamptz not null default now()
);

-- Names nobody may take, so an ordinary person cannot look like the Azaria team or a system account.
create table public.reserved_usernames (
  name text primary key
);
insert into public.reserved_usernames (name) values
  ('admin'), ('administrator'), ('support'), ('azaria'), ('azariabooks'), ('help'), ('root'), ('system'),
  ('official'), ('staff'), ('owner'), ('moderator')
on conflict (name) do nothing;

-- Tries at signing in with a username. A provisional row is written before the password is checked and
-- counts as a failure unless the sign-in succeeds (username_sign_in_ok). The 'global' scope row stays as
-- the attempt count, so one name cannot be ground down and no one can flood the function either.
create table public.username_sign_in_failures (
  id bigint generated always as identity primary key,
  scope text not null check (scope in ('username', 'connection', 'global')),
  key text not null,
  failed_at timestamptz not null default now()
);
create index username_sign_in_failures_scope_idx on public.username_sign_in_failures (scope, key, failed_at desc);
create index username_sign_in_failures_time_idx on public.username_sign_in_failures (failed_at);

alter table public.usernames enable row level security;
alter table public.reserved_usernames enable row level security;
alter table public.username_sign_in_failures enable row level security;
revoke all on public.usernames from public, anon, authenticated;
revoke all on public.reserved_usernames from public, anon, authenticated;
revoke all on public.username_sign_in_failures from public, anon, authenticated;

-- Chosen once and fixed after that (owner's decision): the first save wins and a later one is refused.
-- sync_operations.business_id is nullable, so a person who has no shop yet can still replay a retry.
create or replace function public.rpc_set_username(p_username text, p_client_operation_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_name text;
  v_existing text;
  v_result jsonb;
  v_row public.sync_operations%rowtype;
begin
  if v_uid is null then
    raise exception 'AZ_FORBIDDEN' using errcode = '42501';
  end if;
  if p_client_operation_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  -- A repeat with the same operation id answers what happened the first time. Scoped to this person:
  -- an id that belongs to someone else, or to another kind of write, never returns their answer.
  select * into v_row from public.sync_operations where client_operation_id = p_client_operation_id;
  if found then
    if v_row.actor_id is distinct from v_uid or v_row.kind <> 'set_username' then
      raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
    end if;
    if v_row.status = 'committed' then
      return v_row.result;
    end if;
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  v_name := lower(btrim(coalesce(p_username, '')));
  if v_name !~ '^[a-z][a-z0-9._]{2,19}$' then
    raise exception 'AZ_USERNAME_INVALID' using errcode = '22023';
  end if;
  if exists (select 1 from public.reserved_usernames where name = v_name) then
    raise exception 'AZ_USERNAME_RESERVED' using errcode = '22023';
  end if;

  select username into v_existing from public.usernames where user_id = v_uid;
  if found then
    if v_existing <> v_name then
      raise exception 'AZ_USERNAME_FIXED' using errcode = '22023';
    end if;
  else
    begin
      insert into public.usernames (user_id, username) values (v_uid, v_name);
    exception when unique_violation then
      -- Either the person already has a row (a race with their own duplicate tap), or someone else
      -- took the name first. Read this person's row to tell the two apart.
      select username into v_existing from public.usernames where user_id = v_uid;
      if not found then
        raise exception 'AZ_USERNAME_TAKEN' using errcode = '22023';
      elsif v_existing <> v_name then
        raise exception 'AZ_USERNAME_FIXED' using errcode = '22023';
      end if;
    end;
  end if;

  v_result := jsonb_build_object('username', v_name);
  -- The record of the operation is made in its own subtransaction: if a duplicate tap wins that
  -- insert first, the username row above stays and the winner's committed answer is returned.
  begin
    perform public.sync_record(null::uuid, p_client_operation_id, 'set_username', v_result);
  exception when unique_violation then
    select so.result into v_result from public.sync_operations so
    where so.client_operation_id = p_client_operation_id
      and so.actor_id = v_uid
      and so.kind = 'set_username';
    if not found then
      raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
    end if;
  end;
  return v_result;
end $$;
revoke all on function public.rpc_set_username(text, uuid) from public, anon;
grant execute on function public.rpc_set_username(text, uuid) to authenticated;

-- The signed-in person's own username, or null when they have not chosen one.
create or replace function public.rpc_my_username()
returns text
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null then
    raise exception 'AZ_FORBIDDEN' using errcode = '42501';
  end if;
  return (select username from public.usernames where user_id = auth.uid());
end $$;
revoke all on function public.rpc_my_username() from public, anon;
grant execute on function public.rpc_my_username() to authenticated;

-- The Edge Function `username-sign-in` uses these three with the service role. They never return
-- an email, and the API roles cannot call them.

-- The person behind a username, or null. Never returns an email.
create or replace function public.username_find(p_username text)
returns uuid
language sql stable security definer
set search_path = public, pg_temp
as $$
  select user_id from public.usernames where username = lower(btrim(coalesce(p_username, '')));
$$;
revoke all on function public.username_find(text) from public, anon, authenticated;
grant execute on function public.username_find(text) to service_role;

-- Decides whether a try may go on to check a password, before any password is compared. The provisional
-- rows count as failures unless username_sign_in_ok removes them, so a crash or a wrong password both count.
create or replace function public.username_sign_in_gate(p_username text, p_connection_key text)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_name text := lower(btrim(coalesce(p_username, '')));
  v_connection text := coalesce(p_connection_key, '');
  v_attempt bigint;
  v_connection_row bigint;
begin
  -- One name at a time, so two tries at 4 of 5 cannot both pass.
  perform pg_advisory_xact_lock(hashtextextended('username-sign-in:' || v_name, 0));
  delete from public.username_sign_in_failures where failed_at < now() - interval '24 hours';

  if (select count(*) from public.username_sign_in_failures
      where scope = 'username' and key = v_name and failed_at >= now() - interval '15 minutes') >= 5 then
    return jsonb_build_object('allowed', false, 'reason', 'username');
  end if;
  if (select count(*) from public.username_sign_in_failures
      where scope = 'connection' and key = v_connection and failed_at >= now() - interval '15 minutes') >= 20 then
    return jsonb_build_object('allowed', false, 'reason', 'connection');
  end if;
  if (select count(*) from public.username_sign_in_failures
      where scope = 'global' and failed_at >= now() - interval '5 minutes') >= 100 then
    return jsonb_build_object('allowed', false, 'reason', 'busy');
  end if;

  insert into public.username_sign_in_failures (scope, key) values ('username', v_name) returning id into v_attempt;
  insert into public.username_sign_in_failures (scope, key) values ('connection', v_connection) returning id into v_connection_row;
  insert into public.username_sign_in_failures (scope, key) values ('global', 'all');
  return jsonb_build_object('allowed', true, 'attempt', v_attempt, 'connection', v_connection_row);
end $$;
revoke all on function public.username_sign_in_gate(text, text) from public, anon, authenticated;
grant execute on function public.username_sign_in_gate(text, text) to service_role;

-- The password was right: remove the two provisional rows for this try. The 'global' row stays as the
-- attempt count. Only scopes 'username' and 'connection' are touched.
create or replace function public.username_sign_in_ok(p_attempt bigint, p_connection bigint)
returns void
language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  delete from public.username_sign_in_failures
  where (id = p_attempt and scope = 'username') or (id = p_connection and scope = 'connection');
end $$;
revoke all on function public.username_sign_in_ok(bigint, bigint) from public, anon, authenticated;
grant execute on function public.username_sign_in_ok(bigint, bigint) to service_role;
