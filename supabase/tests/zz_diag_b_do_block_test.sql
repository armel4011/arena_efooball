-- Diagnostic (branche jetable) : même appel sans pgTAP, dans un bloc DO.
begin;
select plan(1);
create temp table _d(r text) on commit drop;
grant all on _d to authenticated;
set local role authenticated;
set local request.jwt.claims = '{"sub":"5ec00000-0000-0000-0000-0000000000a1","role":"authenticated"}';
do $$
begin
  perform public.edge_rate_hit('x', 1, 60);
  insert into _d values ('pas d''erreur');
exception when others then
  insert into _d values (sqlstate);
end;
$$;
reset role;
select is((select r from _d), '42501', 'diag B : refus attendu');
select * from finish();
rollback;
