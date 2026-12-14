-- Owner's word, 2026-12-14: switch Azaria Plus off for every current shop except the ones the team
-- switched Plus on for. Until now the shops that existed on 2026-12-14 kept free Plus through
-- `business_free_plus` (20261220000100). Taking them off that list ends it; a shop with the team's
-- Plus switch on (`business_plus_switches.plus_on`) keeps Plus through the switch, and stays listed so
-- nothing changes for it if the switch is later cleared. Books, logos and every other record are kept.
-- Running this again changes nothing.
delete from public.business_free_plus f
 where not exists (
   select 1 from public.business_plus_switches s
    where s.business_id = f.business_id and s.plus_on
 );
