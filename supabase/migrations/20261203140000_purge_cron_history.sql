-- ════════════════════════════════════════════════════════════════════
-- ARENA — Purge de l'historique pg_cron
-- ════════════════════════════════════════════════════════════════════
-- cron.job_run_details n'était jamais purgé : plusieurs tâches tournent
-- chaque minute, l'historique occupait l'essentiel de la base. On garde
-- 7 jours (diagnostic) et une tâche quotidienne fait le ménage.
-- ════════════════════════════════════════════════════════════════════

delete from cron.job_run_details
where end_time < now() - interval '7 days';

select cron.unschedule(jobid)
from cron.job
where jobname = 'purge_cron_history_daily';

select cron.schedule('purge_cron_history_daily', '40 3 * * *',
  $$delete from cron.job_run_details where end_time < now() - interval '7 days'$$);
