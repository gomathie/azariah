-- Closed days (owner, 2026-12-24): the owner, and people the owner gives the right, may still undo or edit an
-- entry in a closed day. The correction stays on that day. Nobody can add a new entry there.

alter table public.business_memberships add column may_change_closed boolean not null default false;

create or replace function public.may_change_closed(p_business_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.business_memberships m
    where m.business_id = p_business_id and m.user_id = auth.uid() and m.status = 'active'
      and (m.role = 'owner' or m.may_change_closed)
  );
$$;
revoke all on function public.may_change_closed(uuid) from public, anon, authenticated;

create or replace function public.guard_closed_books() returns trigger
language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if not exists (
    select 1 from public.businesses b
    where b.id = new.business_id and new.business_date <= b.books_closed_on
  ) then
    return new;
  end if;
  -- An undo (the status change and its reversal) or the replacement an edit records on the same day. The edit
  -- functions name that day in a transaction-local setting the app cannot write.
  if public.may_change_closed(new.business_id) then
    if tg_op = 'UPDATE' then
      return new;
    end if;
    if new.kind = 'reversal' or new.business_date::text = current_setting('azaria.correcting', true) then
      return new;
    end if;
  end if;
  raise exception 'AZ_BOOKS_CLOSED' using errcode = '22023';
end $$;

-- A staff member with the right may edit or undo an entry in a closed day.
create or replace function public.may_change_entry(p_business_id uuid, p_created_by uuid, p_business_date date)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.business_memberships m
    join public.businesses b on b.id = m.business_id
    where m.business_id = p_business_id and m.user_id = auth.uid() and m.status = 'active'
      and (m.role in ('owner', 'manager')
           or (m.role = 'staff' and p_created_by = auth.uid() and p_business_date = public.shop_today(p_business_id))
           or (m.may_change_closed and p_business_date <= b.books_closed_on))
  );
$$;

do $$
declare
  v_def text;
  v_old text := 'else
    perform public.assert_member(p_business_id, ''{owner,manager}'');';
  v_fn text;
  v_mark text := 'perform set_config(''azaria.changing'', v_tx.id::text, true);';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_reverse_transaction';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'closed rights: the reversal role check is not as expected';
  end if;
  execute replace(v_def, v_old, 'elsif public.may_change_closed(p_business_id) and exists (
    select 1 from public.transactions t join public.businesses b on b.id = t.business_id
    where t.id = p_transaction_id and t.business_id = p_business_id and t.business_date <= b.books_closed_on
  ) then
    perform public.assert_member(p_business_id, ''{owner,manager,staff}'');
  ' || v_old);

  foreach v_fn in array array['rpc_correct_entry', 'rpc_correct_sale'] loop
    select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v_fn;
    if v_def is null or position(v_mark in v_def) = 0 or position('return public.sync_record(' in v_def) = 0 then
      raise exception 'closed rights: % is not as expected', v_fn;
    end if;
    v_def := replace(v_def, v_mark, v_mark || '
  perform set_config(''azaria.correcting'', v_tx.business_date::text, true);');
    v_def := replace(v_def, 'return public.sync_record(', 'perform set_config(''azaria.correcting'', '''', true);
  return public.sync_record(');
    execute v_def;
  end loop;
end $$;

-- What the screens need: the closed date, whether this person may change closed entries, and for the owner
-- the people who can be given the right.
create or replace function public.rpc_closed_books(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_owner boolean;
begin
  perform public.assert_member(p_business_id);
  select exists (
    select 1 from public.business_memberships
    where business_id = p_business_id and user_id = auth.uid() and status = 'active' and role = 'owner'
  ) into v_owner;
  return jsonb_build_object(
    'closed_on', (select books_closed_on from public.businesses where id = p_business_id),
    'may_change', public.may_change_closed(p_business_id),
    'people', case when v_owner then (
      select coalesce(jsonb_agg(jsonb_build_object('user_id', m.user_id, 'name', public.person_label(m.user_id),
               'role', m.role, 'allowed', m.may_change_closed) order by public.person_label(m.user_id)), '[]'::jsonb)
      from public.business_memberships m
      where m.business_id = p_business_id and m.status = 'active' and m.role in ('manager', 'staff'))
    else '[]'::jsonb end);
end $$;
revoke all on function public.rpc_closed_books(uuid) from public, anon;
grant execute on function public.rpc_closed_books(uuid) to authenticated;

create or replace function public.rpc_set_closed_right(
  p_client_operation_id uuid, p_business_id uuid, p_user_id uuid, p_allowed boolean
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner}');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null or p_allowed is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  update public.business_memberships set may_change_closed = p_allowed
  where business_id = p_business_id and user_id = p_user_id and status = 'active' and role in ('manager', 'staff');
  if not found then raise exception 'AZ_NOT_FOUND' using errcode = '22023'; end if;
  perform public.audit(p_business_id, 'books.right', 'business', p_business_id,
    jsonb_build_object('user_id', p_user_id, 'allowed', p_allowed));
  v_result := jsonb_build_object('user_id', p_user_id, 'allowed', p_allowed);
  return public.sync_record(p_business_id, p_client_operation_id, 'closed_right', v_result);
end $$;
revoke all on function public.rpc_set_closed_right(uuid, uuid, uuid, boolean) from public, anon;
grant execute on function public.rpc_set_closed_right(uuid, uuid, uuid, boolean) to authenticated;
