-- Two branches were built side by side: one let an admin change a shop's kind (20261217000200, five
-- kinds), the other added "pharmacy" as a kind (20261218000100). This lets the change accept "pharmacy"
-- too, so the two agree. Nothing else about the function changes; the step stops the migration if the
-- text it expects is not there.
do $$
declare
  v_def text;
  v_old constant text := 'v_type not in (''retail'', ''food'', ''services'', ''salon'', ''other'')';
  v_new constant text := 'v_type not in (''retail'', ''food'', ''services'', ''salon'', ''pharmacy'', ''other'')';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'rpc_admin_set_business_type';
  if v_def is null or (position(v_old in v_def) = 0 and position('''pharmacy''' in v_def) = 0) then
    raise exception 'set business type pharmacy: rpc_admin_set_business_type has changed shape';
  end if;
  if position(v_old in v_def) > 0 then
    execute replace(v_def, v_old, v_new);
  end if;
end $$;
