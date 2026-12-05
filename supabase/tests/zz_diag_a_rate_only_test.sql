-- Diagnostic (branche jetable) : appel interdit d'edge_rate_hit par un joueur, isolé.
begin;
select plan(2);
set local role authenticated;
set local request.jwt.claims = '{"sub":"5ec00000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select throws_ok(
  $$select public.edge_rate_hit('x', 1, 60)$$,
  '42501', null, 'diag A1 : throws_ok errcode + message null');
select throws_ok(
  $$select public.log_security_event('forge')$$,
  '42501', null, 'diag A2 : log_security_event');
select * from finish();
rollback;
