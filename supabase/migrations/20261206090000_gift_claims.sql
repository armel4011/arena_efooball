-- =============================================================================
-- ARENA — Lots physiques, PR 2 : réclamation par le gagnant + suivi livraison
-- =============================================================================
-- Règles décidées (2026-12-05) :
--   * livraison OFFERTE, uniquement dans le pays de la compétition ;
--   * le gagnant a 14 jours pour choisir (lot livré, ou équivalent en argent
--     si l'admin l'a permis) ; rappel à J+7, lot perdu ensuite (l'admin peut
--     prolonger) ;
--   * la valeur estimée reste interne : elle n'est PAS copiée dans la
--     réclamation (lisible par le joueur) ;
--   * aucune vérification d'identité.
--
-- Une réclamation (`gift_claims`) est créée par rang « lot » au moment où le
-- super-admin génère les versements (`generate_payouts`), comme les payouts.
-- Choisir l'argent crée un payout classique (`pending_admin_validation`) que
-- le joueur réclame ensuite comme n'importe quel gain Mobile Money.
-- =============================================================================

create table if not exists public.gift_claims (
  id                   uuid primary key default gen_random_uuid(),
  competition_id       uuid not null references public.competitions(id) on delete restrict,
  user_id              uuid not null references public.profiles(id) on delete restrict,
  rank                 integer not null check (rank between 1 and 128),
  -- Copie du lot au moment de la génération (titre, description, photo,
  -- équivalent argent) — SANS la valeur estimée.
  gift                 jsonb not null,
  currency             text not null,
  country_code         text not null check (country_code ~ '^[A-Z]{2}$'),
  status               text not null default 'awaiting_winner'
    check (status in ('awaiting_winner', 'delivery_requested', 'shipped',
                      'delivered', 'cash_chosen', 'expired', 'cancelled')),
  deadline_at          timestamptz not null,
  reminder_sent_at     timestamptz,
  recipient_name       text,
  recipient_phone      text,
  delivery_city        text,
  delivery_address     text,
  delivery_notes       text,
  address_submitted_at timestamptz,
  shipped_at           timestamptz,
  delivered_at         timestamptz,
  admin_note           text,
  handled_by           uuid references public.profiles(id) on delete set null,
  payout_id            uuid references public.payouts(id) on delete set null,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  constraint gift_claims_competition_rank_key unique (competition_id, rank),
  constraint gift_claims_address_present check (
    status not in ('delivery_requested', 'shipped', 'delivered')
    or (recipient_name is not null and recipient_phone is not null
        and delivery_city is not null and delivery_address is not null)
  )
);

comment on table public.gift_claims is
  'Lots physiques gagnés : choix du gagnant (livraison ou équivalent argent), '
  'adresse de livraison et suivi admin. Écritures uniquement via RPC.';

create index if not exists idx_gift_claims_user on public.gift_claims (user_id);
create index if not exists idx_gift_claims_status_deadline
  on public.gift_claims (status, deadline_at);
create index if not exists idx_gift_claims_country on public.gift_claims (country_code);
create index if not exists idx_gift_claims_payout on public.gift_claims (payout_id)
  where payout_id is not null;
create index if not exists idx_gift_claims_handled_by on public.gift_claims (handled_by)
  where handled_by is not null;

alter table public.gift_claims enable row level security;

drop policy if exists gift_claims_select_own on public.gift_claims;
create policy gift_claims_select_own on public.gift_claims
  for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists gift_claims_select_admin on public.gift_claims;
create policy gift_claims_select_admin on public.gift_claims
  for select to authenticated
  using (
    public.is_admin()
    and public.admin_can_section((select auth.uid()), 'payouts')
    and public.admin_can_country((select auth.uid()), country_code)
  );

revoke all on public.gift_claims from anon, public;
revoke insert, update, delete on public.gift_claims from authenticated;
grant select on public.gift_claims to authenticated;

-- ─── Création des réclamations (interne, appelée par generate_payouts) ──────

create or replace function public._create_gift_claims(p_competition_id uuid)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_gifts    jsonb;
  v_currency text;
  v_country  text;
  v_name     text;
  g          jsonb;
  v_rank     integer;
  v_user     uuid;
  v_id       uuid;
  v_count    integer := 0;
begin
  select prize_gifts, registration_currency, country_code, name
    into v_gifts, v_currency, v_country, v_name
    from public.competitions
   where id = p_competition_id;
  if v_gifts is null or jsonb_typeof(v_gifts) <> 'array' then
    return 0;
  end if;

  for g in select * from jsonb_array_elements(v_gifts) loop
    v_rank := (g->>'rank')::integer;
    select player_id into v_user
      from public.competition_registrations
     where competition_id = p_competition_id and final_rank = v_rank
     limit 1;
    continue when v_user is null;

    insert into public.gift_claims
      (competition_id, user_id, rank, gift, currency, country_code, deadline_at)
    values
      (p_competition_id, v_user, v_rank, g - 'estimated_value', v_currency,
       v_country, now() + interval '14 days')
    on conflict (competition_id, rank) do nothing
    returning id into v_id;

    if v_id is not null then
      insert into public.notifications (user_id, type, title, body, data)
      values (v_user, 'gift_won', 'Tu as gagné un lot !',
        'Félicitations ! Tu as remporté « ' || (g->>'title') || ' » à « '
          || v_name || ' ». Indique dans l''app comment le recevoir sous 14 jours.',
        jsonb_build_object('competition_id', p_competition_id, 'rank', v_rank,
                           'gift_claim_id', v_id, 'route', '/payments/history'));
      v_count := v_count + 1;
    end if;
    v_id := null;
  end loop;

  return v_count;
end;
$$;

revoke execute on function public._create_gift_claims(uuid) from anon, public, authenticated;

-- ─── generate_payouts : crée aussi les réclamations de lots ─────────────────
-- Reprise de la version prod (2026-12-05) ; changements :
--   * contrôle des litiges AVANT le retour anticipé « payouts déjà générés » ;
--   * création des réclamations de lots (idempotente) ;
--   * le total renvoyé compte versements + lots.

create or replace function public.generate_payouts(p_competition_id uuid)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_status              public.competition_status;
  v_pool                numeric;
  v_dist                jsonb;
  v_gifts               jsonb;
  v_currency            text;
  v_name                text;
  v_country             text;
  v_n                   integer;
  i                     integer;
  v_amount              numeric;
  v_user                uuid;
  v_count               integer := 0;
  v_gift_count          integer := 0;
  v_had_prize           boolean := false;
  v_collected           numeric := 0;
  v_paid_total          numeric := 0;
  v_dist_total          numeric := 0;
  v_authorized_subsidy  numeric := 0;
begin
  if not public.is_super_admin() then
    raise exception 'Reserve au super-admin' using errcode = '42501';
  end if;

  select status, prize_pool_local, prize_distribution, prize_gifts,
         registration_currency, name, country_code, authorized_subsidy_local
    into v_status, v_pool, v_dist, v_gifts, v_currency, v_name, v_country,
         v_authorized_subsidy
    from public.competitions
    where id = p_competition_id;
  if not found then
    raise exception 'Competition introuvable' using errcode = 'P0002';
  end if;

  if not public.admin_can_section(auth.uid(), 'payouts') then
    raise exception 'Compte non autorise sur les versements' using errcode = '42501';
  end if;
  if not public.admin_can_country(auth.uid(), v_country) then
    raise exception 'Compte non autorise sur ce pays' using errcode = '42501';
  end if;

  if v_status <> 'completed' then
    raise exception 'Les versements ne se generent qu''une fois la competition terminee'
      using errcode = '42501';
  end if;

  if exists (select 1 from public.disputes d
               join public.matches m on m.id = d.match_id
              where m.competition_id = p_competition_id
                and d.status in ('open', 'bot_review', 'admin_review')) then
    raise exception 'Un litige est encore ouvert sur cette competition'
      using errcode = '42501';
  end if;

  -- Lots physiques (idempotent : un seul par rang).
  v_gift_count := public._create_gift_claims(p_competition_id);
  if jsonb_typeof(v_gifts) = 'array' and jsonb_array_length(v_gifts) > 0
     and v_gift_count = 0
     and not exists (select 1 from public.gift_claims
                      where competition_id = p_competition_id) then
    raise exception 'Aucun joueur classe pour les rangs a lot. Publie d''abord le classement final, puis genere les versements.'
      using errcode = 'P0002';
  end if;

  if exists (select 1 from public.payouts where competition_id = p_competition_id) then
    return v_gift_count;
  end if;
  if v_dist is null or jsonb_typeof(v_dist) <> 'array' then
    return v_gift_count;
  end if;

  select coalesce(sum(
           case when coalesce(nullif(val, '')::numeric, 0) > 0
                then nullif(val, '')::numeric else 0 end), 0)
    into v_dist_total
    from jsonb_array_elements_text(v_dist) as e(val);
  if v_dist_total > 0 and coalesce(v_pool, 0) <= 0 then
    raise exception 'Cagnotte non declaree (prize_pool_local = 0) alors que des prix sont prevus. Renseigne la cagnotte de la competition avant de generer les versements.'
      using errcode = '23514';
  end if;

  select coalesce(sum(amount_local), 0) into v_collected
    from public.payments
    where competition_id = p_competition_id and status = 'succeeded';

  v_n := jsonb_array_length(v_dist);
  i := 1;
  while i <= v_n loop
    v_amount := coalesce((v_dist->>(i - 1))::numeric, 0);
    if v_amount > 0 then
      v_had_prize := true;
      select player_id into v_user
        from public.competition_registrations
        where competition_id = p_competition_id and final_rank = i
        limit 1;
      if v_user is not null then
        v_paid_total := v_paid_total + v_amount;
        if v_pool is not null and v_pool > 0 and v_paid_total > v_pool then
          raise exception 'Versements (%) superieurs a la cagnotte declaree (% %). Verifie la repartition des gains.',
            v_paid_total, v_pool, v_currency
            using errcode = '23514';
        end if;

        insert into public.payouts
          (user_id, competition_id, amount_local, currency, status, rank,
           payout_provider, country_code)
        values
          (v_user, p_competition_id, v_amount, v_currency,
           'pending_admin_validation', i, 'mobile_money_manual', v_country);

        insert into public.notifications (user_id, type, title, body, data)
        values (v_user, 'payout_available', 'Tu as gagne !',
          'Felicitations ! Tu as remporte ' || v_amount::text || ' ' || v_currency
            || ' a « ' || v_name || ' ». Reclame tes gains dans l''app pour '
            || 'recevoir ton versement Mobile Money.',
          jsonb_build_object('competition_id', p_competition_id, 'rank', i,
                             'amount_local', v_amount, 'route', '/payments/history'));
        v_count := v_count + 1;
      end if;
    end if;
    i := i + 1;
  end loop;

  if v_count = 0 and v_had_prize then
    raise exception 'Aucun joueur classe pour les rangs recompenses. Publie d''abord le classement final, puis genere les versements.'
      using errcode = 'P0002';
  end if;

  if v_paid_total > v_collected then
    insert into public.admin_audit_log
      (admin_id, action, target_type, target_id, after_state)
    values (
      auth.uid(), 'payout_pool_subsidy', 'competition', p_competition_id,
      jsonb_build_object('paid_total', v_paid_total, 'collected_fees', v_collected,
                         'actual_subsidy', v_paid_total - v_collected,
                         'authorized_subsidy', coalesce(v_authorized_subsidy, 0),
                         'currency', v_currency, 'payouts_count', v_count));
  end if;

  return v_count + v_gift_count;
end;
$$;

revoke execute on function public.generate_payouts(uuid) from anon, public;
grant execute on function public.generate_payouts(uuid) to authenticated;

-- ─── File « à générer » : inclut les compétitions à lots ───────────────────

create or replace function public.competitions_pending_payout()
returns table (
  id               uuid,
  name             text,
  prize_pool_local numeric,
  currency         text,
  completed_at     timestamptz
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_super_admin() then
    raise exception 'Reserve au super-admin' using errcode = '42501';
  end if;

  return query
    select c.id, c.name, c.prize_pool_local, c.registration_currency, c.updated_at
      from public.competitions c
     where c.status = 'completed'
       and (
         (c.prize_pool_local > 0
          and not exists (select 1 from public.payouts p
                           where p.competition_id = c.id))
         or (jsonb_array_length(c.prize_gifts) > 0
             and not exists (select 1 from public.gift_claims gc
                              where gc.competition_id = c.id))
       )
     order by c.updated_at desc;
end;
$$;

revoke execute on function public.competitions_pending_payout() from anon, public;
grant execute on function public.competitions_pending_payout() to authenticated;

-- ─── Joueur : prendre l'équivalent en argent ───────────────────────────────

create or replace function public.gift_claim_choose_cash(p_claim_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  c          public.gift_claims%rowtype;
  v_amount   numeric;
  v_payout   uuid;
begin
  select * into c from public.gift_claims where id = p_claim_id for update;
  if not found or c.user_id is distinct from auth.uid() then
    raise exception 'Lot introuvable' using errcode = 'P0002';
  end if;
  if c.status <> 'awaiting_winner' then
    raise exception 'Ce lot a deja ete traite' using errcode = '42501';
  end if;
  if c.deadline_at <= now() then
    raise exception 'Le delai pour reclamer ce lot est depasse' using errcode = '42501';
  end if;
  v_amount := coalesce(nullif(c.gift->>'cash_alternative', '')::numeric, 0);
  if v_amount <= 0 then
    raise exception 'Ce lot ne peut pas etre echange contre de l''argent'
      using errcode = '42501';
  end if;

  insert into public.payouts
    (user_id, competition_id, amount_local, currency, status, rank,
     payout_provider, country_code)
  values
    (c.user_id, c.competition_id, v_amount, c.currency,
     'pending_admin_validation', c.rank, 'mobile_money_manual', c.country_code)
  returning id into v_payout;

  update public.gift_claims
     set status = 'cash_chosen', payout_id = v_payout, updated_at = now()
   where id = c.id;

  return v_payout;
end;
$$;

revoke execute on function public.gift_claim_choose_cash(uuid) from anon, public;
grant execute on function public.gift_claim_choose_cash(uuid) to authenticated;

-- ─── Joueur : adresse de livraison (modifiable tant que non expédié) ───────

create or replace function public.gift_claim_submit_address(
  p_claim_id uuid,
  p_name     text,
  p_phone    text,
  p_city     text,
  p_address  text,
  p_notes    text default null
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  c       public.gift_claims%rowtype;
  v_name  text := btrim(coalesce(p_name, ''));
  v_phone text := btrim(coalesce(p_phone, ''));
  v_city  text := btrim(coalesce(p_city, ''));
  v_addr  text := btrim(coalesce(p_address, ''));
  v_notes text := nullif(btrim(coalesce(p_notes, '')), '');
begin
  select * into c from public.gift_claims where id = p_claim_id for update;
  if not found or c.user_id is distinct from auth.uid() then
    raise exception 'Lot introuvable' using errcode = 'P0002';
  end if;
  if c.status not in ('awaiting_winner', 'delivery_requested') then
    raise exception 'Ce lot ne peut plus etre modifie' using errcode = '42501';
  end if;
  if c.status = 'awaiting_winner' and c.deadline_at <= now() then
    raise exception 'Le delai pour reclamer ce lot est depasse' using errcode = '42501';
  end if;

  if char_length(v_name) not between 2 and 80 then
    raise exception 'Nom du destinataire invalide' using errcode = '22023';
  end if;
  if v_phone !~ '^\+?[0-9 ]{6,20}$' then
    raise exception 'Numero de telephone invalide' using errcode = '22023';
  end if;
  if char_length(v_city) not between 2 and 60 then
    raise exception 'Ville invalide' using errcode = '22023';
  end if;
  if char_length(v_addr) not between 5 and 200 then
    raise exception 'Adresse invalide' using errcode = '22023';
  end if;
  if v_notes is not null and char_length(v_notes) > 200 then
    raise exception 'Indications trop longues (200 caracteres au plus)'
      using errcode = '22023';
  end if;

  update public.gift_claims
     set status = 'delivery_requested',
         recipient_name = v_name,
         recipient_phone = v_phone,
         delivery_city = v_city,
         delivery_address = v_addr,
         delivery_notes = v_notes,
         address_submitted_at = now(),
         updated_at = now()
   where id = c.id;
end;
$$;

revoke execute on function public.gift_claim_submit_address(uuid, text, text, text, text, text)
  from anon, public;
grant execute on function public.gift_claim_submit_address(uuid, text, text, text, text, text)
  to authenticated;

-- ─── Admin : expédié / livré / prolonger / annuler ─────────────────────────

create or replace function public.admin_update_gift_claim(
  p_claim_id   uuid,
  p_action     text,
  p_note       text default null,
  p_extra_days integer default null
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  c        public.gift_claims%rowtype;
  v_note   text := nullif(btrim(coalesce(p_note, '')), '');
  v_title  text;
  v_status text;
begin
  if not public.is_admin() then
    raise exception 'Reserve aux administrateurs' using errcode = '42501';
  end if;
  select * into c from public.gift_claims where id = p_claim_id for update;
  if not found then
    raise exception 'Lot introuvable' using errcode = 'P0002';
  end if;
  if not public.admin_can_section(auth.uid(), 'payouts') then
    raise exception 'Compte non autorise sur les versements' using errcode = '42501';
  end if;
  if not public.admin_can_country(auth.uid(), c.country_code) then
    raise exception 'Compte non autorise sur ce pays' using errcode = '42501';
  end if;
  if v_note is not null and char_length(v_note) > 300 then
    raise exception 'Note trop longue (300 caracteres au plus)' using errcode = '22023';
  end if;

  v_title := c.gift->>'title';

  if p_action = 'ship' then
    if c.status <> 'delivery_requested' then
      raise exception 'Le lot doit avoir une adresse de livraison' using errcode = '42501';
    end if;
    v_status := 'shipped';
    update public.gift_claims
       set status = v_status, shipped_at = now()
     where id = c.id;
    insert into public.notifications (user_id, type, title, body, data)
    values (c.user_id, 'gift_shipped', 'Ton lot est en route',
      '« ' || v_title || ' » a été expédié.'
        || coalesce(' ' || v_note, ''),
      jsonb_build_object('gift_claim_id', c.id, 'route', '/payments/history'));

  elsif p_action = 'deliver' then
    if c.status not in ('delivery_requested', 'shipped') then
      raise exception 'Le lot n''est pas en cours de livraison' using errcode = '42501';
    end if;
    v_status := 'delivered';
    update public.gift_claims
       set status = v_status, delivered_at = now(),
           shipped_at = coalesce(shipped_at, now())
     where id = c.id;
    insert into public.notifications (user_id, type, title, body, data)
    values (c.user_id, 'gift_delivered', 'Lot livré',
      '« ' || v_title || ' » est marqué comme livré. Bon jeu !',
      jsonb_build_object('gift_claim_id', c.id, 'route', '/payments/history'));

  elsif p_action = 'extend' then
    if c.status not in ('awaiting_winner', 'expired') then
      raise exception 'Seul un lot en attente ou expire peut etre prolonge'
        using errcode = '42501';
    end if;
    if p_extra_days is null or p_extra_days not between 1 and 60 then
      raise exception 'Prolongation : entre 1 et 60 jours' using errcode = '22023';
    end if;
    v_status := 'awaiting_winner';
    update public.gift_claims
       set status = v_status,
           deadline_at = greatest(now(), deadline_at)
                         + make_interval(days => p_extra_days),
           reminder_sent_at = null
     where id = c.id;
    insert into public.notifications (user_id, type, title, body, data)
    values (c.user_id, 'gift_extended', 'Délai prolongé',
      'Tu as ' || p_extra_days || ' jour(s) de plus pour réclamer « '
        || v_title || ' ».',
      jsonb_build_object('gift_claim_id', c.id, 'route', '/payments/history'));

  elsif p_action = 'cancel' then
    if c.status not in ('awaiting_winner', 'delivery_requested', 'expired') then
      raise exception 'Ce lot ne peut plus etre annule' using errcode = '42501';
    end if;
    if v_note is null then
      raise exception 'Indique la raison de l''annulation' using errcode = '22023';
    end if;
    v_status := 'cancelled';
    update public.gift_claims set status = v_status where id = c.id;
    insert into public.notifications (user_id, type, title, body, data)
    values (c.user_id, 'gift_cancelled', 'Lot annulé',
      'Le lot « ' || v_title || ' » a été annulé : ' || v_note,
      jsonb_build_object('gift_claim_id', c.id, 'route', '/payments/history'));

  else
    raise exception 'Action inconnue' using errcode = '22023';
  end if;

  update public.gift_claims
     set handled_by = auth.uid(),
         admin_note = coalesce(v_note, admin_note),
         updated_at = now()
   where id = c.id;

  insert into public.admin_audit_log
    (admin_id, action, target_type, target_id, after_state)
  values (auth.uid(), 'gift_claim_' || p_action, 'gift_claim', c.id,
    jsonb_build_object('from', c.status, 'to', v_status,
                       'competition_id', c.competition_id, 'rank', c.rank,
                       'note', v_note, 'extra_days', p_extra_days));
end;
$$;

revoke execute on function public.admin_update_gift_claim(uuid, text, text, integer)
  from anon, public;
grant execute on function public.admin_update_gift_claim(uuid, text, text, integer)
  to authenticated;

-- ─── Échéances : rappel à J+7, expiration à J+14 (cron horaire) ────────────

create or replace function public.process_gift_claim_deadlines()
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  r       record;
  v_count integer := 0;
begin
  for r in
    update public.gift_claims
       set reminder_sent_at = now(), updated_at = now()
     where status = 'awaiting_winner'
       and reminder_sent_at is null
       and deadline_at > now()
       and deadline_at <= now() + interval '7 days'
    returning id, user_id, gift->>'title' as title, deadline_at
  loop
    insert into public.notifications (user_id, type, title, body, data)
    values (r.user_id, 'gift_reminder', 'N''oublie pas ton lot',
      'Il te reste jusqu''au ' || to_char(r.deadline_at at time zone 'Africa/Douala', 'DD/MM')
        || ' pour réclamer « ' || r.title || ' ».',
      jsonb_build_object('gift_claim_id', r.id, 'route', '/payments/history'));
    v_count := v_count + 1;
  end loop;

  for r in
    update public.gift_claims
       set status = 'expired', updated_at = now()
     where status = 'awaiting_winner'
       and deadline_at <= now()
    returning id, user_id, gift->>'title' as title
  loop
    insert into public.notifications (user_id, type, title, body, data)
    values (r.user_id, 'gift_expired', 'Délai dépassé',
      'Le délai pour réclamer « ' || r.title || ' » est dépassé. '
        || 'Contacte le support si tu penses qu''il y a une erreur.',
      jsonb_build_object('gift_claim_id', r.id, 'route', '/payments/history'));
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;

revoke execute on function public.process_gift_claim_deadlines() from anon, public, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid)
       from cron.job where jobname = 'process_gift_claim_deadlines_hourly';
    perform cron.schedule('process_gift_claim_deadlines_hourly', '23 * * * *',
      'select public.process_gift_claim_deadlines()');
  end if;
end;
$$;

-- ─── Textes légaux mis à jour (lots physiques, adresse de livraison) ───────
-- Même valeur que kCguVersion (lib/core/legal/legal_docs.dart).
update public.app_config
set value = to_jsonb('2026-12-05.2'::text)
where key = 'cgu_version';
