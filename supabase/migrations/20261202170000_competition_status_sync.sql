-- ════════════════════════════════════════════════════════════════════
-- Statut des compétitions : rattrapage de deux correctifs jamais appliqués
-- ════════════════════════════════════════════════════════════════════
-- 20260613120000 (partie b) et 20260613140000 sont dans le dépôt mais n'ont
-- jamais été appliquées en production. Conséquences :
--   * une compétition pleine reste « inscriptions ouvertes » tant que le
--     tableau n'est pas généré (génération auto désactivée, ou en échec) ;
--   * un échec de génération ou de planification du tableau n'est visible
--     nulle part (simple WARNING), alors que l'admin sait afficher
--     `last_bracket_error`.
--
-- On ne rejoue PAS 20260613120000 telle quelle : elle redéfinit aussi
-- try_schedule_next_round, dont la version en production est plus récente
-- (phases, walkover, slots vides). Seuls les deux manques sont repris, à
-- partir des versions de production des fonctions. Idempotent : sans effet
-- sur une base où les migrations de juin sont déjà passées.
-- ════════════════════════════════════════════════════════════════════

-- ─── 1. Visibilité des échecs de tableau ────────────────────────────
alter table public.competitions
  add column if not exists last_bracket_error text,
  add column if not exists last_bracket_error_at timestamptz;

comment on column public.competitions.last_bracket_error is
  'Dernier échec de génération/planification auto du tableau (NULL si aucun).';

create or replace function public.trigger_auto_generate_bracket()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
DECLARE
  v_comp record;
  v_confirmed_count integer;
BEGIN
  SELECT * INTO v_comp FROM competitions WHERE id = NEW.competition_id;
  IF NOT FOUND THEN RETURN NEW; END IF;

  IF NOT v_comp.auto_generate_bracket
     OR v_comp.status::text NOT IN ('registration_open', 'registration_closed')
     OR EXISTS (SELECT 1 FROM matches WHERE competition_id = v_comp.id) THEN
    RETURN NEW;
  END IF;

  SELECT count(*) INTO v_confirmed_count
    FROM competition_registrations
   WHERE competition_id = v_comp.id AND status = 'confirmed';

  IF v_confirmed_count < v_comp.max_players THEN
    RETURN NEW;
  END IF;

  BEGIN
    CASE v_comp.format::text
      WHEN 'single_elimination' THEN
        PERFORM generate_single_elim_bracket(v_comp.id);
      WHEN 'round_robin' THEN
        PERFORM generate_round_robin_bracket(v_comp.id);
      WHEN 'groups_then_knockout' THEN
        PERFORM generate_groups_then_knockout_bracket(v_comp.id);
      ELSE
        UPDATE competitions
           SET last_bracket_error    = 'generation: format non pris en charge ' || v_comp.format::text,
               last_bracket_error_at = now()
         WHERE id = v_comp.id;
        RAISE WARNING 'Auto-bracket: unsupported format % for competition %', v_comp.format, v_comp.id;
    END CASE;
  EXCEPTION WHEN OTHERS THEN
    UPDATE competitions
       SET last_bracket_error    = 'generation: ' || SQLERRM,
           last_bracket_error_at = now()
     WHERE id = v_comp.id;
    RAISE WARNING 'Auto-bracket generation failed for %: %', v_comp.id, SQLERRM;
  END;

  RETURN NEW;
END;
$function$;

create or replace function public.trigger_try_schedule_next_round()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
BEGIN
  IF NEW.status::text IN ('completed', 'forfeited', 'cancelled')
     AND (OLD.status IS NULL OR OLD.status::text NOT IN ('completed', 'forfeited', 'cancelled')) THEN
    BEGIN
      PERFORM try_schedule_next_round(NEW.id);
    EXCEPTION WHEN OTHERS THEN
      UPDATE competitions
         SET last_bracket_error    = 'planification: ' || SQLERRM,
             last_bracket_error_at = now()
       WHERE id = NEW.competition_id;
      RAISE WARNING 'try_schedule_next_round failed for match %: %', NEW.id, SQLERRM;
    END;
  END IF;
  RETURN NEW;
END;
$function$;

-- ─── 2. Inscriptions fermées dès que la compétition est pleine ──────
-- Ordre des triggers AFTER (alphabétique) : compteur, puis celui-ci, puis la
-- génération du tableau (qui accepte registration_open et _closed).
create or replace function public.trigger_close_registrations_when_full()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
DECLARE
  v_status      text;
  v_max_players integer;
  v_confirmed   integer;
BEGIN
  SELECT status::text, max_players INTO v_status, v_max_players
    FROM competitions WHERE id = NEW.competition_id;
  IF NOT FOUND OR v_status <> 'registration_open' THEN
    RETURN NEW;
  END IF;

  -- Recompte direct : ne dépend pas de l'ordre de mise à jour du compteur.
  SELECT count(*) INTO v_confirmed
    FROM competition_registrations
   WHERE competition_id = NEW.competition_id AND status = 'confirmed';

  IF v_confirmed >= v_max_players THEN
    UPDATE competitions
       SET status = 'registration_closed'::competition_status, updated_at = now()
     WHERE id = NEW.competition_id
       AND status = 'registration_open'::competition_status;
  END IF;
  RETURN NEW;
END;
$function$;

revoke all on function public.trigger_close_registrations_when_full()
  from public, anon, authenticated;

drop trigger if exists tz_close_registrations_on_insert on public.competition_registrations;
create trigger tz_close_registrations_on_insert
  after insert on public.competition_registrations
  for each row
  execute function public.trigger_close_registrations_when_full();

drop trigger if exists tz_close_registrations_on_update on public.competition_registrations;
create trigger tz_close_registrations_on_update
  after update on public.competition_registrations
  for each row
  when (old.status is distinct from new.status and new.status = 'confirmed')
  execute function public.trigger_close_registrations_when_full();
