-- Events as a kind of shop (owner, 2026-12-14: "label and categories only for the events kind"),
-- for DJs, photographers, videographers, decorators and other event work. Only the kind and the
-- starting categories change; invoices, receipts and every other screen are the same as for any shop.
-- A new events shop gets: money-in categories Bookings, Show, Event covering, Equipment hire,
-- Prints and albums;
-- extra spending categories Equipment and repairs, Crew and helpers; and a stock category
-- Event supplies. Existing shops are not changed.
--
-- create_business_core and rpc_admin_set_business_type are patched in place from their current
-- text, so nothing else in them changes; each step stops the migration if the text it expects is
-- not there.

alter table public.businesses drop constraint businesses_business_type_check;
alter table public.businesses add constraint businesses_business_type_check
  check (business_type in ('retail', 'food', 'services', 'salon', 'pharmacy', 'events', 'other'));

do $$
declare
  v_def text;
  v_list_old constant text := '''salon'', ''pharmacy'', ''other'')';
  v_list_new constant text := '''salon'', ''pharmacy'', ''events'', ''other'')';
  v_sale_old constant text := '(''pharmacy'', ''Supplements and vitamins'', 3), (''pharmacy'', ''Medical supplies'', 4)';
  v_sale_new constant text := '(''pharmacy'', ''Supplements and vitamins'', 3), (''pharmacy'', ''Medical supplies'', 4),
      (''events'', ''Bookings'', 1), (''events'', ''Show'', 2), (''events'', ''Event covering'', 3),
      (''events'', ''Equipment hire'', 4), (''events'', ''Prints and albums'', 5)';
  v_cost_old constant text := '(''pharmacy'', ''Cold chain and storage'', 6), (''pharmacy'', ''Licensing and regulatory'', 7)';
  v_cost_new constant text := '(''pharmacy'', ''Cold chain and storage'', 6), (''pharmacy'', ''Licensing and regulatory'', 7),
      (''events'', ''Equipment and repairs'', 6), (''events'', ''Crew and helpers'', 7)';
  v_stock_old constant text := 'when ''pharmacy'' then ''Medicines and pharmaceuticals''';
  v_stock_new constant text := 'when ''pharmacy'' then ''Medicines and pharmaceuticals''
                when ''events'' then ''Event supplies''';
begin
  -- shop set-up
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'create_business_core';
  if v_def is null
     or position(v_list_old in v_def) = 0
     or position(v_sale_old in v_def) = 0
     or position(v_cost_old in v_def) = 0
     or position(v_stock_old in v_def) = 0 then
    raise exception 'events kind: create_business_core has changed shape';
  end if;
  v_def := replace(v_def, v_list_old, v_list_new);
  v_def := replace(v_def, v_sale_old, v_sale_new);
  v_def := replace(v_def, v_cost_old, v_cost_new);
  v_def := replace(v_def, v_stock_old, v_stock_new);
  execute v_def;

  -- an admin changing a shop's kind
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'rpc_admin_set_business_type';
  if v_def is null or position(v_list_old in v_def) = 0 then
    raise exception 'events kind: rpc_admin_set_business_type has changed shape';
  end if;
  execute replace(v_def, v_list_old, v_list_new);
end $$;
