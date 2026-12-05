-- Early features 3 to 8 (ADR-015): `oversight`, `weekly_summary`, `stock`, `loan_record`, `branches`, `tax`.
-- All stay hidden until the team switches them on for a shop (20261213000100).
-- None of them changes an entry: they read the books, or keep small records of their own.

-- ---------------------------------------------------------------------------------------------------------
-- 3. oversight: staff count the cash at the end of the day; the owner reads the day.
-- ---------------------------------------------------------------------------------------------------------

create table public.day_closes (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  business_date date not null,
  money_account_id uuid not null references public.money_accounts (id) on delete restrict,
  expected_minor bigint not null,
  counted_minor bigint not null check (counted_minor >= 0),
  note text check (note is null or char_length(note) <= 200),
  closed_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index day_closes_business_idx on public.day_closes (business_id, business_date desc, created_at desc);
alter table public.day_closes enable row level security;
revoke all on public.day_closes from public, anon, authenticated;
create trigger day_closes_clean before insert or update on public.day_closes
  for each row execute function public.clean_text_columns('note');

-- The name a shop sees for one of its people.
create or replace function public.person_label(p_user_id uuid)
returns text
language sql stable security definer
set search_path = public, pg_temp
as $$
  select coalesce(nullif(btrim(p.display_name), ''), split_part(u.email, '@', 1))
  from auth.users u left join public.profiles p on p.id = u.id
  where u.id = p_user_id;
$$;
revoke all on function public.person_label(uuid) from public, anon, authenticated;

-- Count the money in one account. The books say what should be there; the person says what is there.
create or replace function public.rpc_close_day(
  p_client_operation_id uuid, p_business_id uuid, p_money_account_id uuid, p_counted_minor bigint, p_note text default null
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_expected bigint;
  v_note text := nullif(btrim(public.clean_text(coalesce(p_note, ''))), '');
  v_id uuid;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  perform public.assert_feature(p_business_id, 'oversight');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null or p_counted_minor is null or p_counted_minor < 0
     or p_counted_minor > 900000000000000 or (v_note is not null and char_length(v_note) > 200) then
    raise exception 'AZ_INVALID_AMOUNT' using errcode = '22023';
  end if;
  select balance_minor into v_expected from public.v_account_balances
  where business_id = p_business_id and money_account_id = p_money_account_id and is_active;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  insert into public.day_closes (business_id, business_date, money_account_id, expected_minor, counted_minor, note, closed_by)
  values (p_business_id, public.shop_today(p_business_id), p_money_account_id, v_expected, p_counted_minor, v_note, auth.uid())
  returning id into v_id;
  perform public.audit(p_business_id, 'day.counted', 'money_account', p_money_account_id,
    jsonb_build_object('expected_minor', v_expected, 'counted_minor', p_counted_minor));
  v_result := jsonb_build_object('id', v_id, 'expected_minor', v_expected, 'counted_minor', p_counted_minor,
                                 'difference_minor', p_counted_minor - v_expected);
  return public.sync_record(p_business_id, p_client_operation_id, 'close_day', v_result);
end $$;
revoke all on function public.rpc_close_day(uuid, uuid, uuid, bigint, text) from public, anon;
grant execute on function public.rpc_close_day(uuid, uuid, uuid, bigint, text) to authenticated;

-- One day in the shop, for the owner or manager: what was entered, by whom, what was undone, what was counted.
create or replace function public.rpc_day_summary(p_business_id uuid, p_date date default null)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_today date := public.shop_today(p_business_id);
  v_day date;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  perform public.assert_feature(p_business_id, 'oversight');
  v_day := coalesce(p_date, v_today);
  if v_day > v_today or v_day < v_today - 366 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  return jsonb_build_object(
    'date', v_day,
    'is_today', v_day = v_today,
    'sales_minor', coalesce((select sum(amount_minor) from public.transactions
      where business_id = p_business_id and business_date = v_day and kind = 'sale' and status = 'posted'), 0),
    'sales_count', (select count(*) from public.transactions
      where business_id = p_business_id and business_date = v_day and kind = 'sale' and status = 'posted'),
    'received_minor', coalesce((select sum(amount_minor) from public.transactions
      where business_id = p_business_id and business_date = v_day and kind = 'collection' and status = 'posted'), 0),
    'spent_minor', coalesce((select sum(amount_minor) from public.transactions
      where business_id = p_business_id and business_date = v_day and kind in ('expense', 'stock_purchase') and status = 'posted'), 0),
    'spent_count', (select count(*) from public.transactions
      where business_id = p_business_id and business_date = v_day and kind in ('expense', 'stock_purchase') and status = 'posted'),
    'people', coalesce((
      select jsonb_agg(jsonb_build_object('name', x.name, 'entries', x.n) order by x.n desc, x.name)
      from (select public.person_label(t.created_by) as name, count(*) as n
            from public.transactions t
            where t.business_id = p_business_id and t.business_date = v_day and t.kind <> 'reversal'
            group by t.created_by) x), '[]'::jsonb),
    'undone', coalesce((
      select jsonb_agg(jsonb_build_object('kind', o.kind, 'amount_minor', o.amount_minor, 'entry_date', o.business_date,
                                          'by', public.person_label(r.created_by), 'at', r.created_at)
                       order by r.created_at)
      from public.transactions r
      join public.transactions o on o.id = r.reverses_transaction_id
      where r.business_id = p_business_id and r.kind = 'reversal' and r.business_date = v_day), '[]'::jsonb),
    'counts', coalesce((
      select jsonb_agg(jsonb_build_object('account', a.name, 'expected_minor', c.expected_minor,
                                          'counted_minor', c.counted_minor,
                                          'difference_minor', c.counted_minor - c.expected_minor,
                                          'note', c.note, 'by', public.person_label(c.closed_by), 'at', c.created_at)
                       order by c.created_at)
      from public.day_closes c join public.money_accounts a on a.id = c.money_account_id
      where c.business_id = p_business_id and c.business_date = v_day), '[]'::jsonb));
end $$;
revoke all on function public.rpc_day_summary(uuid, date) from public, anon;
grant execute on function public.rpc_day_summary(uuid, date) to authenticated;

-- ---------------------------------------------------------------------------------------------------------
-- 4. weekly_summary: the last seven days beside the seven before, in figures the app turns into plain words.
-- ---------------------------------------------------------------------------------------------------------

create or replace function public.rpc_week_summary(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_today date := public.shop_today(p_business_id);
begin
  perform public.assert_member(p_business_id);
  perform public.assert_feature(p_business_id, 'weekly_summary');
  return (
    with t as (
      select kind, amount_minor, business_date, (business_date > v_today - 7) as this_week
      from public.transactions
      where business_id = p_business_id and status = 'posted'
        and business_date > v_today - 14 and business_date <= v_today
    ), best as (
      select business_date, sum(amount_minor) as s from t where this_week and kind = 'sale'
      group by business_date order by s desc, business_date desc limit 1
    )
    select jsonb_build_object(
      'from', v_today - 6, 'to', v_today,
      'sales_minor', coalesce((select sum(amount_minor) from t where this_week and kind = 'sale'), 0),
      'sales_count', (select count(*) from t where this_week and kind = 'sale'),
      'sales_before_minor', coalesce((select sum(amount_minor) from t where not this_week and kind = 'sale'), 0),
      'received_minor', coalesce((select sum(amount_minor) from t where this_week and kind = 'collection'), 0),
      'spent_minor', coalesce((select sum(amount_minor) from t where this_week and kind in ('expense', 'stock_purchase')), 0),
      'spent_before_minor', coalesce((select sum(amount_minor) from t where not this_week and kind in ('expense', 'stock_purchase')), 0),
      'best_day', (select business_date from best),
      'best_day_minor', (select s from best),
      'owing_count', (select count(*) from public.v_customer_balances v where v.business_id = p_business_id and v.outstanding_minor > 0),
      'owing_minor', coalesce((select sum(v.outstanding_minor) from public.v_customer_balances v
                               where v.business_id = p_business_id and v.outstanding_minor > 0), 0)));
end $$;
revoke all on function public.rpc_week_summary(uuid) from public, anon;
grant execute on function public.rpc_week_summary(uuid) to authenticated;

-- ---------------------------------------------------------------------------------------------------------
-- 5. stock: a list of items and how many are left. Counted beside the books, not inside them: a sale entry
--    does not move stock in this first version (the sale form has no items).
-- ---------------------------------------------------------------------------------------------------------

create table public.stock_items (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  low_at numeric(12, 2) not null default 0 check (low_at >= 0 and low_at <= 1000000),
  is_active boolean not null default true,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index stock_items_name_idx on public.stock_items (business_id, lower(name)) where is_active;
alter table public.stock_items enable row level security;
revoke all on public.stock_items from public, anon, authenticated;
create trigger stock_items_clean before insert or update on public.stock_items
  for each row execute function public.clean_text_columns('name');

create table public.stock_movements (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  item_id uuid not null references public.stock_items (id) on delete cascade,
  kind text not null check (kind in ('in', 'sold', 'count')),
  -- Signed: added stock is above zero, sold stock below. A count stores the difference it found.
  quantity numeric(12, 2) not null,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index stock_movements_item_idx on public.stock_movements (business_id, item_id, created_at desc);
alter table public.stock_movements enable row level security;
revoke all on public.stock_movements from public, anon, authenticated;

create or replace function public.rpc_stock_list(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_rows jsonb;
begin
  perform public.assert_member(p_business_id);
  perform public.assert_feature(p_business_id, 'stock');
  select coalesce(jsonb_agg(to_jsonb(x) order by x.low desc, x.name), '[]'::jsonb) into v_rows
  from (
    select i.id, i.name, i.low_at, coalesce(m.quantity, 0) as quantity, coalesce(m.sold_30d, 0) as sold_30d,
           (coalesce(m.quantity, 0) <= i.low_at) as low
    from public.stock_items i
    left join lateral (
      select sum(sm.quantity) as quantity,
             -sum(sm.quantity) filter (where sm.kind = 'sold' and sm.created_at > now() - interval '30 days') as sold_30d
      from public.stock_movements sm where sm.item_id = i.id
    ) m on true
    where i.business_id = p_business_id and i.is_active
  ) x;
  return jsonb_build_object(
    'items', v_rows,
    'low_count', (select count(*) from jsonb_array_elements(v_rows) r where (r ->> 'low')::boolean));
end $$;
revoke all on function public.rpc_stock_list(uuid) from public, anon;
grant execute on function public.rpc_stock_list(uuid) to authenticated;

-- Add an item (p_item_id null) or change its name and warning level. p_quantity is what is on the shelf now,
-- for a new item only.
create or replace function public.rpc_save_stock_item(
  p_client_operation_id uuid, p_business_id uuid, p_item_id uuid, p_name text, p_low_at numeric, p_quantity numeric default 0
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_name text := btrim(public.clean_text(coalesce(p_name, '')));
  v_low numeric := coalesce(p_low_at, 0);
  v_quantity numeric := coalesce(p_quantity, 0);
  v_id uuid := p_item_id;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  perform public.assert_feature(p_business_id, 'stock');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null or char_length(v_name) not between 1 and 80
     or v_low < 0 or v_low > 1000000 or v_quantity < 0 or v_quantity > 1000000 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  if exists (select 1 from public.stock_items where business_id = p_business_id and is_active
             and lower(name) = lower(v_name) and id is distinct from p_item_id) then
    raise exception 'AZ_NAME_TAKEN' using errcode = '23505';
  end if;
  if v_id is null then
    insert into public.stock_items (business_id, name, low_at, created_by)
    values (p_business_id, v_name, v_low, auth.uid()) returning id into v_id;
    if v_quantity > 0 then
      insert into public.stock_movements (business_id, item_id, kind, quantity, created_by)
      values (p_business_id, v_id, 'count', v_quantity, auth.uid());
    end if;
  else
    update public.stock_items set name = v_name, low_at = v_low, updated_at = now()
    where id = v_id and business_id = p_business_id and is_active;
    if not found then
      raise exception 'AZ_NOT_FOUND' using errcode = '22023';
    end if;
  end if;
  v_result := jsonb_build_object('id', v_id);
  return public.sync_record(p_business_id, p_client_operation_id, 'save_stock_item', v_result);
end $$;
revoke all on function public.rpc_save_stock_item(uuid, uuid, uuid, text, numeric, numeric) from public, anon;
grant execute on function public.rpc_save_stock_item(uuid, uuid, uuid, text, numeric, numeric) to authenticated;

-- 'in': stock arrived. 'sold': stock went out. 'count': this many are on the shelf now.
create or replace function public.rpc_stock_move(
  p_client_operation_id uuid, p_business_id uuid, p_item_id uuid, p_kind text, p_quantity numeric
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_now numeric;
  v_change numeric;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  perform public.assert_feature(p_business_id, 'stock');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null or p_kind is null or p_kind not in ('in', 'sold', 'count')
     or p_quantity is null or p_quantity < 0 or p_quantity > 1000000
     or (p_kind <> 'count' and p_quantity = 0) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  perform 1 from public.stock_items where id = p_item_id and business_id = p_business_id and is_active for update;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  select coalesce(sum(quantity), 0) into v_now from public.stock_movements where item_id = p_item_id;
  v_change := case p_kind when 'in' then p_quantity when 'sold' then -p_quantity else p_quantity - v_now end;
  if p_kind = 'sold' and p_quantity > v_now then
    raise exception 'AZ_NOT_ENOUGH_STOCK' using errcode = '22023';
  end if;
  if v_change <> 0 then
    insert into public.stock_movements (business_id, item_id, kind, quantity, created_by)
    values (p_business_id, p_item_id, p_kind, v_change, auth.uid());
  end if;
  v_result := jsonb_build_object('id', p_item_id, 'quantity', v_now + v_change);
  return public.sync_record(p_business_id, p_client_operation_id, 'stock_move', v_result);
end $$;
revoke all on function public.rpc_stock_move(uuid, uuid, uuid, text, numeric) from public, anon;
grant execute on function public.rpc_stock_move(uuid, uuid, uuid, text, numeric) to authenticated;

create or replace function public.rpc_remove_stock_item(p_client_operation_id uuid, p_business_id uuid, p_item_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  perform public.assert_feature(p_business_id, 'stock');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  update public.stock_items set is_active = false, updated_at = now()
  where id = p_item_id and business_id = p_business_id and is_active;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  v_result := jsonb_build_object('id', p_item_id, 'removed', true);
  return public.sync_record(p_business_id, p_client_operation_id, 'remove_stock_item', v_result);
end $$;
revoke all on function public.rpc_remove_stock_item(uuid, uuid, uuid) from public, anon;
grant execute on function public.rpc_remove_stock_item(uuid, uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------------------------------------
-- 6. loan_record: a statement of the business, month by month, that the owner can hand to a lender by link.
--    The link shows the figures as they stood on the day it was made, kept by Azaria, so they cannot be edited.
-- ---------------------------------------------------------------------------------------------------------

create table public.business_statement_shares (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  token text not null unique check (token ~ '^[A-Za-z0-9_-]{22}$'),
  months integer not null check (months in (3, 6, 12)),
  snapshot jsonb not null,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  revoked_at timestamptz
);
create unique index business_statement_shares_one_active_idx
  on public.business_statement_shares (business_id) where revoked_at is null;
alter table public.business_statement_shares enable row level security;
revoke all on public.business_statement_shares from public, anon, authenticated;

-- The figures. Each line is a plain total from the books; nothing is taken away from anything else.
create or replace function public.business_statement(p_business_id uuid, p_months integer)
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  with m as (
    select (date_trunc('month', public.shop_today(p_business_id)) - make_interval(months => n))::date as first_day
    from generate_series(0, p_months - 1) n
  ), t as (
    select date_trunc('month', business_date)::date as first_day, kind, amount_minor, business_date
    from public.transactions
    where business_id = p_business_id and status = 'posted'
      and business_date >= (select min(first_day) from m)
  )
  select jsonb_build_object(
    'business_name', b.name,
    'business_type', b.business_type,
    'business_phone', b.phone,
    'currency_code', b.currency_code,
    'using_since', b.created_at::date,
    'as_of', public.shop_today(p_business_id),
    'months', (
      select jsonb_agg(jsonb_build_object(
        'month', to_char(m.first_day, 'YYYY-MM'),
        'sales_minor', coalesce((select sum(amount_minor) from t where t.first_day = m.first_day and kind = 'sale'), 0),
        'sales_count', (select count(*) from t where t.first_day = m.first_day and kind = 'sale'),
        'received_minor', coalesce((select sum(amount_minor) from t where t.first_day = m.first_day and kind = 'collection'), 0),
        'spent_minor', coalesce((select sum(amount_minor) from t where t.first_day = m.first_day and kind in ('expense', 'stock_purchase')), 0),
        'days_with_entries', (select count(distinct business_date) from t where t.first_day = m.first_day)
      ) order by m.first_day)
      from m),
    'customers_owe_minor', coalesce((select sum(v.outstanding_minor) from public.v_customer_balances v
                                     where v.business_id = p_business_id and v.outstanding_minor > 0), 0),
    'money_available_minor', coalesce((select sum(a.balance_minor) from public.v_account_balances a
                                       where a.business_id = p_business_id and a.is_active), 0),
    'loans_to_pay_minor', coalesce((select sum(l.outstanding_minor) from public.v_loan_balances l
                                    where l.business_id = p_business_id), 0))
  from public.businesses b where b.id = p_business_id;
$$;
revoke all on function public.business_statement(uuid, integer) from public, anon, authenticated;

create or replace function public.rpc_business_statement(p_business_id uuid, p_months integer default 6)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id, '{owner}');
  perform public.assert_feature(p_business_id, 'loan_record');
  if p_months is null or p_months not in (3, 6, 12) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  return jsonb_build_object(
    'statement', public.business_statement(p_business_id, p_months),
    'share', (select jsonb_build_object('token', s.token, 'months', s.months, 'created_at', s.created_at)
              from public.business_statement_shares s
              where s.business_id = p_business_id and s.revoked_at is null));
end $$;
revoke all on function public.rpc_business_statement(uuid, integer) from public, anon;
grant execute on function public.rpc_business_statement(uuid, integer) to authenticated;

-- Make a new link. Any earlier link stops working, so one statement is out at a time.
create or replace function public.rpc_share_business_statement(p_client_operation_id uuid, p_business_id uuid, p_months integer)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_token text;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner}');
  perform public.assert_feature(p_business_id, 'loan_record');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null or p_months is null or p_months not in (3, 6, 12) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  update public.business_statement_shares set revoked_at = now()
  where business_id = p_business_id and revoked_at is null;
  v_token := public.new_share_token();
  insert into public.business_statement_shares (business_id, token, months, snapshot, created_by)
  values (p_business_id, v_token, p_months, public.business_statement(p_business_id, p_months), auth.uid());
  perform public.audit(p_business_id, 'statement.shared', 'business', p_business_id, jsonb_build_object('months', p_months));
  v_result := jsonb_build_object('token', v_token, 'months', p_months, 'created_at', now());
  return public.sync_record(p_business_id, p_client_operation_id, 'share_business_statement', v_result);
end $$;
revoke all on function public.rpc_share_business_statement(uuid, uuid, integer) from public, anon;
grant execute on function public.rpc_share_business_statement(uuid, uuid, integer) to authenticated;

create or replace function public.rpc_stop_business_statement(p_client_operation_id uuid, p_business_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_count integer;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner}');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  update public.business_statement_shares set revoked_at = now()
  where business_id = p_business_id and revoked_at is null;
  get diagnostics v_count = row_count;
  if v_count > 0 then
    perform public.audit(p_business_id, 'statement.share_stopped', 'business', p_business_id, null);
  end if;
  v_result := jsonb_build_object('stopped', v_count > 0);
  return public.sync_record(p_business_id, p_client_operation_id, 'stop_business_statement', v_result);
end $$;
revoke all on function public.rpc_stop_business_statement(uuid, uuid) from public, anon;
grant execute on function public.rpc_stop_business_statement(uuid, uuid) to authenticated;

-- What a lender sees: the figures kept on the day the link was made. Null for any code that is not active.
create or replace function public.public_get_business_statement(p_token text)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  if p_token is null or p_token !~ '^[A-Za-z0-9_-]{22}$' then
    return null;
  end if;
  return (select s.snapshot || jsonb_build_object('made_at', s.created_at, 'months_asked', s.months)
          from public.business_statement_shares s where s.token = p_token and s.revoked_at is null);
end $$;
revoke all on function public.public_get_business_statement(text) from public;
grant execute on function public.public_get_business_statement(text) to anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------
-- 7. branches: every shop the person owns or manages, side by side. Shown when any one of them has the feature.
-- ---------------------------------------------------------------------------------------------------------

create or replace function public.rpc_my_shops_summary()
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null then
    raise exception 'AZ_FORBIDDEN' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.business_memberships m
    where m.user_id = auth.uid() and m.status = 'active' and m.role in ('owner', 'manager')
      and public.has_feature(m.business_id, 'branches')) then
    raise exception 'AZ_FEATURE_OFF' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', b.id, 'name', b.name, 'currency_code', b.currency_code, 'role', m.role,
      'sales_today_minor', coalesce((select sum(t.amount_minor) from public.transactions t
        where t.business_id = b.id and t.kind = 'sale' and t.status = 'posted'
          and t.business_date = public.shop_today(b.id)), 0),
      'sales_week_minor', coalesce((select sum(t.amount_minor) from public.transactions t
        where t.business_id = b.id and t.kind = 'sale' and t.status = 'posted'
          and t.business_date > public.shop_today(b.id) - 7), 0),
      'money_available_minor', coalesce((select sum(a.balance_minor) from public.v_account_balances a
        where a.business_id = b.id and a.is_active), 0),
      'customers_owe_minor', coalesce((select sum(v.outstanding_minor) from public.v_customer_balances v
        where v.business_id = b.id and v.outstanding_minor > 0), 0)
    ) order by b.created_at)
    from public.business_memberships m
    join public.businesses b on b.id = m.business_id
    where m.user_id = auth.uid() and m.status = 'active' and m.role in ('owner', 'manager')), '[]'::jsonb);
end $$;
revoke all on function public.rpc_my_shops_summary() from public, anon;
grant execute on function public.rpc_my_shops_summary() to authenticated;

-- ---------------------------------------------------------------------------------------------------------
-- 8. tax: sales month by month, and an estimate at a rate the owner types. Azaria holds no tax rate of its
--    own and files nothing: a wrong built-in rate would hurt people.
-- ---------------------------------------------------------------------------------------------------------

create table public.tax_settings (
  business_id uuid primary key references public.businesses (id) on delete cascade,
  rate_percent numeric(5, 2) not null check (rate_percent >= 0 and rate_percent <= 50),
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users (id) on delete set null
);
alter table public.tax_settings enable row level security;
revoke all on public.tax_settings from public, anon, authenticated;

create or replace function public.rpc_tax_summary(p_business_id uuid, p_year integer default null)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_today date := public.shop_today(p_business_id);
  v_year integer := coalesce(p_year, extract(year from v_today)::integer);
  v_rate numeric;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  perform public.assert_feature(p_business_id, 'tax');
  if v_year < 2000 or v_year > extract(year from v_today)::integer then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  select rate_percent into v_rate from public.tax_settings where business_id = p_business_id;
  return (
    with m as (
      select make_date(v_year, n, 1) as first_day from generate_series(1, 12) n
      where make_date(v_year, n, 1) <= v_today
    ), s as (
      select m.first_day,
             coalesce((select sum(t.amount_minor) from public.transactions t
                       where t.business_id = p_business_id and t.kind = 'sale' and t.status = 'posted'
                         and t.business_date >= m.first_day
                         and t.business_date < (m.first_day + interval '1 month')::date), 0)::bigint as sales_minor
      from m
    )
    select jsonb_build_object(
      'year', v_year,
      'rate_percent', v_rate,
      'months', coalesce((select jsonb_agg(jsonb_build_object(
          'month', to_char(s.first_day, 'YYYY-MM'), 'sales_minor', s.sales_minor,
          'estimate_minor', case when v_rate is null then null else round(s.sales_minor * v_rate / 100)::bigint end
        ) order by s.first_day) from s), '[]'::jsonb),
      'sales_minor', coalesce((select sum(s.sales_minor) from s), 0),
      'estimate_minor', case when v_rate is null then null
                             else coalesce((select sum(round(s.sales_minor * v_rate / 100)) from s), 0)::bigint end));
end $$;
revoke all on function public.rpc_tax_summary(uuid, integer) from public, anon;
grant execute on function public.rpc_tax_summary(uuid, integer) to authenticated;

create or replace function public.rpc_save_tax_rate(p_client_operation_id uuid, p_business_id uuid, p_rate_percent numeric)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  perform public.assert_feature(p_business_id, 'tax');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null or p_rate_percent is null or p_rate_percent < 0 or p_rate_percent > 50 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  insert into public.tax_settings (business_id, rate_percent, updated_by)
  values (p_business_id, round(p_rate_percent, 2), auth.uid())
  on conflict (business_id) do update
    set rate_percent = excluded.rate_percent, updated_at = now(), updated_by = excluded.updated_by;
  perform public.audit(p_business_id, 'tax.rate_saved', 'business', p_business_id,
    jsonb_build_object('rate_percent', round(p_rate_percent, 2)));
  v_result := jsonb_build_object('rate_percent', round(p_rate_percent, 2));
  return public.sync_record(p_business_id, p_client_operation_id, 'save_tax_rate', v_result);
end $$;
revoke all on function public.rpc_save_tax_rate(uuid, uuid, numeric) from public, anon;
grant execute on function public.rpc_save_tax_rate(uuid, uuid, numeric) to authenticated;
