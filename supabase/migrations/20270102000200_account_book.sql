-- The account book (design docs/superpowers/specs/2026-12-24-account-book-design.md, step 2): each line says what
-- it was, who it was with and the balance after it. The balance is worked out here, never stored (ADR-003).
-- Opening and closing cover the whole range; at most 500 lines come back (the newest), and `more` says so.
create or replace function public.rpc_report_account_statement(p_business_id uuid, p_from date, p_to date, p_filters jsonb default '{}')
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_account uuid := nullif(p_filters ->> 'money_account_id', '')::uuid;
  v_opening bigint;
  v_lines jsonb;
  v_count bigint;
  v_total bigint;
begin
  perform public.assert_member(p_business_id);
  if v_account is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  select coalesce(sum(amount_minor), 0) into v_opening
  from public.money_movements
  where business_id = p_business_id and money_account_id = v_account and business_date < p_from;

  with lines as (
    select mm.id, mm.business_date, mm.created_at, mm.amount_minor, mm.transaction_id,
           t.kind, t.description, t.note, c.name as contact_name,
           v_opening + sum(mm.amount_minor) over (order by mm.business_date, mm.created_at, mm.id) as balance_minor
    from public.money_movements mm
    join public.transactions t on t.id = mm.transaction_id
    left join public.contacts c on c.id = t.contact_id and c.business_id = t.business_id
    where mm.business_id = p_business_id and mm.money_account_id = v_account
      and mm.business_date between p_from and p_to
      -- An undone entry and its reversal on the same date add to zero, so leaving both out keeps every balance.
      and not public.cancels_same_day(t)
  ), newest as (
    select * from lines order by business_date desc, created_at desc, id desc limit 500
  )
  select (select count(*) from lines),
         (select coalesce(jsonb_agg(jsonb_build_object(
            'date', business_date,
            'kind', kind,
            'description', coalesce(description, note),
            'contact', contact_name,
            'amount_minor', amount_minor,
            'balance_minor', balance_minor,
            'transaction_id', transaction_id
          ) order by business_date, created_at, id), '[]'::jsonb) from newest)
  into v_count, v_lines;

  select coalesce(sum(amount_minor), 0) into v_total
  from public.money_movements
  where business_id = p_business_id and money_account_id = v_account and business_date between p_from and p_to;

  return jsonb_build_object('opening_minor', v_opening, 'lines', v_lines,
    'closing_minor', v_opening + v_total, 'more', v_count > 500);
end $$;

-- A customer's history lines can be opened: each carries its entry's id.
do $$
declare
  v_def text;
  v_old text := '''date'', line_date,';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_get_customer_statement';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'account book: the customer statement no longer builds its lines the expected way';
  end if;
  if position('''transaction_id'', id,' in v_def) = 0 then
    execute replace(v_def, v_old, '''transaction_id'', id,
    ' || v_old);
  end if;
end $$;
