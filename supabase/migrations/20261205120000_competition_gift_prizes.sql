-- =============================================================================
-- ARENA — Lots physiques (cadeaux) par rang + sponsor de compétition
-- =============================================================================
-- Un rang récompensé peut gagner un CADEAU (objet) au lieu d'un montant.
--   * `competitions.prize_gifts` : liste JSON d'objets, un par rang « cadeau » :
--       { rank, title, description?, photo_url?, estimated_value?,
--         cash_alternative? }
--     `cash_alternative` (montant > 0) = l'admin autorise le gagnant à demander
--     l'équivalent en argent ; absent/null = cadeau seulement.
--     Un rang cadeau garde 0 dans `prize_distribution` : aucun versement Mobile
--     Money n'est généré pour lui (generate_payouts ignore les montants nuls).
--   * `competitions.sponsor_name` / `sponsor_logo_url` : sponsor facultatif.
--   * Bucket public `competition-media` : photos des lots et logos (écriture
--     admin uniquement, pas de listing public).
--   * `competition_has_prize` compte aussi les lots → barrière de preuve
--     anti-triche et crédits de compétitions gratuites s'appliquent.
--   * Les lots sont des données « financières » : leur modification après
--     création reste réservée au super-admin (même garde que les montants).
--
-- La remise au gagnant (choix cadeau / argent, adresse, livraison) viendra
-- dans une migration suivante.
-- =============================================================================

-- ─── 1. Colonnes ─────────────────────────────────────────────────────────────
alter table public.competitions
  add column if not exists prize_gifts jsonb not null default '[]'::jsonb,
  add column if not exists sponsor_name text,
  add column if not exists sponsor_logo_url text;

comment on column public.competitions.prize_gifts is
  'Lots physiques par rang : [{rank, title, description, photo_url, '
  'estimated_value, cash_alternative}]. Un rang cadeau vaut 0 dans '
  'prize_distribution. cash_alternative > 0 = équivalent argent autorisé.';
comment on column public.competitions.sponsor_name is
  'Sponsor facultatif de la compétition (affiché « offert par »).';
comment on column public.competitions.sponsor_logo_url is
  'URL publique du logo du sponsor (bucket competition-media).';

-- ─── 2. Validation des lots ──────────────────────────────────────────────────
create or replace function public.prize_gifts_valid(p_gifts jsonb, p_dist jsonb)
returns boolean
language plpgsql
immutable
set search_path = public, pg_temp
as $$
declare
  g jsonb;
  v_rank int;
  v_seen int[] := '{}';
  v_amount numeric;
begin
  if p_gifts is null or jsonb_typeof(p_gifts) <> 'array' then
    return false;
  end if;
  if jsonb_array_length(p_gifts) > 128 then
    return false;
  end if;
  for g in select value from jsonb_array_elements(p_gifts) loop
    if jsonb_typeof(g) <> 'object'
       or jsonb_typeof(g->'rank') <> 'number'
       or jsonb_typeof(g->'title') <> 'string' then
      return false;
    end if;
    v_rank := (g->>'rank')::numeric::int;
    if v_rank < 1 or v_rank > 128 or (g->>'rank')::numeric <> v_rank
       or v_rank = any(v_seen) then
      return false;
    end if;
    v_seen := v_seen || v_rank;
    if length(btrim(g->>'title')) not between 2 and 80 then
      return false;
    end if;
    if g ? 'description' and jsonb_typeof(g->'description') <> 'null'
       and (jsonb_typeof(g->'description') <> 'string'
            or length(g->>'description') > 280) then
      return false;
    end if;
    if g ? 'photo_url' and jsonb_typeof(g->'photo_url') <> 'null'
       and (jsonb_typeof(g->'photo_url') <> 'string'
            or g->>'photo_url' !~ '^https://') then
      return false;
    end if;
    if g ? 'estimated_value' and jsonb_typeof(g->'estimated_value') <> 'null'
       and (jsonb_typeof(g->'estimated_value') <> 'number'
            or (g->>'estimated_value')::numeric < 0) then
      return false;
    end if;
    if g ? 'cash_alternative' and jsonb_typeof(g->'cash_alternative') <> 'null'
       and (jsonb_typeof(g->'cash_alternative') <> 'number'
            or (g->>'cash_alternative')::numeric <= 0) then
      return false;
    end if;
    -- Un rang cadeau ne cumule pas un montant dans la répartition.
    if p_dist is not null and jsonb_typeof(p_dist) = 'array'
       and v_rank <= jsonb_array_length(p_dist) then
      v_amount := coalesce(nullif(p_dist->>(v_rank - 1), '')::numeric, 0);
      if v_amount > 0 then
        return false;
      end if;
    end if;
  end loop;
  return true;
end;
$$;

alter table public.competitions
  drop constraint if exists competitions_prize_gifts_valid;
alter table public.competitions
  add constraint competitions_prize_gifts_valid
  check (public.prize_gifts_valid(prize_gifts, prize_distribution));

alter table public.competitions
  drop constraint if exists competitions_sponsor_len;
alter table public.competitions
  add constraint competitions_sponsor_len check (
    (sponsor_name is null or length(sponsor_name) <= 60)
    and (sponsor_logo_url is null or sponsor_logo_url ~ '^https://')
  );

-- ─── 3. Droits colonne (la table est accordée colonne par colonne) ───────────
grant select (prize_gifts, sponsor_name, sponsor_logo_url)
  on public.competitions to anon, authenticated;
grant insert (prize_gifts, sponsor_name, sponsor_logo_url),
      update (prize_gifts, sponsor_name, sponsor_logo_url)
  on public.competitions to authenticated;

-- ─── 4. Un lot est un prix ───────────────────────────────────────────────────
create or replace function public.competition_has_prize(p_competition_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.competitions c
    where c.id = p_competition_id
      and (
        coalesce(c.prize_pool_local, 0) > 0
        or exists (
          select 1
          from jsonb_array_elements_text(
            case when jsonb_typeof(c.prize_distribution) = 'array'
                 then c.prize_distribution else '[]'::jsonb end
          ) as e(val)
          where coalesce(nullif(e.val, '')::numeric, 0) > 0
        )
        or (jsonb_typeof(c.prize_gifts) = 'array'
            and jsonb_array_length(c.prize_gifts) > 0)
      )
  );
$$;

-- ─── 5. Les lots suivent la garde des montants (super-admin seul) ────────────
create or replace function public.guard_competitions_financial_columns()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if current_user in ('authenticated', 'anon') and not public.is_super_admin() then
    if new.prize_pool_local is distinct from old.prize_pool_local
       or new.commission_xaf is distinct from old.commission_xaf
       or new.commission_pct is distinct from old.commission_pct
       or new.prize_distribution is distinct from old.prize_distribution
       or new.prize_gifts is distinct from old.prize_gifts
       or new.authorized_subsidy_local is distinct from old.authorized_subsidy_local
       or new.registration_fee is distinct from old.registration_fee
       or new.registration_currency is distinct from old.registration_currency
       or (new.status is distinct from old.status
           and new.status::text = 'completed'
           and public.competition_has_prize(old.id))
    then
      raise exception 'Modification interdite : les montants et lots d''une compétition (frais, cagnotte, commission, répartition, lots, subvention) sont réservés au super-admin'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

-- ─── 6. Bucket des photos de lots et logos ───────────────────────────────────
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'competition-media', 'competition-media', true, 5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- Lecture : URL publique (CDN), sans listing anon/joueur.
drop policy if exists "competition_media_admin_list" on storage.objects;
create policy "competition_media_admin_list"
  on storage.objects for select
  to authenticated
  using (bucket_id = 'competition-media' and public.is_admin());

drop policy if exists "competition_media_admin_insert" on storage.objects;
create policy "competition_media_admin_insert"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'competition-media' and public.is_admin());

drop policy if exists "competition_media_admin_update" on storage.objects;
create policy "competition_media_admin_update"
  on storage.objects for update
  to authenticated
  using (bucket_id = 'competition-media' and public.is_admin());

drop policy if exists "competition_media_admin_delete" on storage.objects;
create policy "competition_media_admin_delete"
  on storage.objects for delete
  to authenticated
  using (bucket_id = 'competition-media' and public.is_admin());
