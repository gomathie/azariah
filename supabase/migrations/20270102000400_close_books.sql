-- Closing the books (design docs/superpowers/specs/2026-12-24-account-book-design.md, step 3): the owner picks a
-- date; nothing dated on or before it can be added, undone or edited until the owner moves the date back. Undo is
-- refused as well as new entries, because undoing takes the entry out of that period's sales and spending totals.

alter table public.businesses add column books_closed_on date;

create or replace function public.guard_closed_books() returns trigger
language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if exists (
    select 1 from public.businesses b
    where b.id = new.business_id and new.business_date <= b.books_closed_on
  ) then
    raise exception 'AZ_BOOKS_CLOSED' using errcode = '22023';
  end if;
  return new;
end $$;
revoke all on function public.guard_closed_books() from public, anon, authenticated;
-- On insert: every path that records an entry. On status: undoing or editing one.
create trigger transactions_guard_closed_books_insert before insert on public.transactions
  for each row execute function public.guard_closed_books();
create trigger transactions_guard_closed_books_update before update of status, business_date, amount_minor on public.transactions
  for each row execute function public.guard_closed_books();

-- p_through null reopens everything.
create or replace function public.rpc_close_books(p_client_operation_id uuid, p_business_id uuid, p_through date)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_before date;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner}');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;
  if p_client_operation_id is null or p_through >= public.shop_today(p_business_id) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  select books_closed_on into v_before from public.businesses where id = p_business_id for update;
  update public.businesses set books_closed_on = p_through where id = p_business_id;
  perform public.audit(p_business_id, 'books.closed', 'business', p_business_id,
    jsonb_build_object('from', v_before, 'to', p_through));
  v_result := jsonb_build_object('closed_on', p_through);
  return public.sync_record(p_business_id, p_client_operation_id, 'close_books', v_result);
end $$;
revoke all on function public.rpc_close_books(uuid, uuid, date) from public, anon;
grant execute on function public.rpc_close_books(uuid, uuid, date) to authenticated;
