-- Dyad schema. Run once in the Supabase SQL editor (or `supabase db push`).
--
-- The streak itself is never stored. It is derived on device from check-ins, so the server's job
-- is to make the check-in history trustworthy:
--   * you can only check in for yourself,
--   * only into a pairing you belong to,
--   * only for *today* in the pairing's timezone (no backdating a missed day),
--   * at most once per person per day.
-- If those hold, the derived streak cannot be faked.

-- ---------------------------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------------------------

create table if not exists public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 40),
  created_at   timestamptz not null default now()
);

create table if not exists public.pairings (
  id          uuid primary key default gen_random_uuid(),
  goal        text not null check (char_length(goal) between 1 and 80),
  stake       text check (stake is null or char_length(stake) <= 120),
  time_zone   text not null,
  is_solo     boolean not null default false,
  invite_code text not null unique,
  created_by  uuid not null references auth.users (id) on delete cascade,
  created_at  timestamptz not null default now()
);

create table if not exists public.pairing_members (
  pairing_id uuid not null references public.pairings (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  joined_at  timestamptz not null default now(),
  primary key (pairing_id, user_id)
);
create index if not exists pairing_members_user_idx on public.pairing_members (user_id);

create table if not exists public.checkins (
  id         uuid primary key default gen_random_uuid(),
  pairing_id uuid not null references public.pairings (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  day        date not null,
  proof_id   text,
  note       text check (note is null or char_length(note) <= 140),
  created_at timestamptz not null default now(),
  unique (pairing_id, user_id, day)
);
create index if not exists checkins_pairing_idx on public.checkins (pairing_id, day desc);

create table if not exists public.comments (
  id         uuid primary key default gen_random_uuid(),
  pairing_id uuid not null references public.pairings (id) on delete cascade,
  author_id  uuid not null references auth.users (id) on delete cascade,
  day        date not null,
  body       text not null check (char_length(body) between 1 and 500),
  created_at timestamptz not null default now()
);
create index if not exists comments_pairing_idx on public.comments (pairing_id, day);

-- Reactions are ephemeral in the UI. Only a tally is kept, for the head-to-head stats.
create table if not exists public.reactions (
  id         bigint generated always as identity primary key,
  pairing_id uuid not null references public.pairings (id) on delete cascade,
  sender_id  uuid not null references auth.users (id) on delete cascade,
  emoji      text not null check (char_length(emoji) <= 8),
  created_at timestamptz not null default now()
);
create index if not exists reactions_pairing_idx on public.reactions (pairing_id);

-- ---------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------

-- Security definer so policies can ask "is the caller in this pairing" without recursing into
-- pairing_members' own policy.
create or replace function public.is_member(p_pairing uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.pairing_members
    where pairing_id = p_pairing and user_id = auth.uid()
  );
$$;

create or replace function public.shares_pairing_with(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.pairing_members a
    join public.pairing_members b on a.pairing_id = b.pairing_id
    where a.user_id = auth.uid() and b.user_id = p_user
  );
$$;

-- Today, in the pairing's own timezone. Both partners share this boundary.
create or replace function public.pairing_today(p_pairing uuid)
returns date
language sql
stable
security definer
set search_path = public
as $$
  select (now() at time zone p.time_zone)::date
  from public.pairings p
  where p.id = p_pairing;
$$;

-- ---------------------------------------------------------------------------------------------
-- Check-in integrity: no backdating, no future-dating.
-- ---------------------------------------------------------------------------------------------

create or replace function public.enforce_checkin_today()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.day <> public.pairing_today(new.pairing_id) then
    raise exception 'Check-ins only count for today in the pairing''s timezone'
      using errcode = 'check_violation';
  end if;
  new.created_at := now();
  return new;
end;
$$;

drop trigger if exists checkins_today on public.checkins;
create trigger checkins_today
  before insert on public.checkins
  for each row execute function public.enforce_checkin_today();

-- ---------------------------------------------------------------------------------------------
-- RPCs: creating and joining pairings go through the server so invite codes stay unguessable
-- to the client and a pairing can never hold more than two people.
-- ---------------------------------------------------------------------------------------------

create or replace function public.create_pairing(
  p_goal text,
  p_time_zone text,
  p_stake text default null
)
returns public.pairings
language plpgsql
security definer
set search_path = public
as $$
declare
  -- No vowels, no 0/O or 1/I: a code read aloud can't spell anything or be misheard.
  alphabet constant text := 'BCDFGHJKLMNPQRSTVWXYZ23456789';
  code     text;
  result   public.pairings;
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  if not exists (select 1 from pg_timezone_names where name = p_time_zone) then
    raise exception 'Unknown timezone %', p_time_zone;
  end if;

  loop
    code := '';
    for i in 1..6 loop
      code := code || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;
    exit when not exists (select 1 from public.pairings where invite_code = code);
  end loop;

  insert into public.pairings (goal, stake, time_zone, invite_code, created_by)
  values (trim(p_goal), nullif(trim(coalesce(p_stake, '')), ''), p_time_zone, code, auth.uid())
  returning * into result;

  insert into public.pairing_members (pairing_id, user_id) values (result.id, auth.uid());
  return result;
end;
$$;

create or replace function public.join_pairing(p_code text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  target public.pairings;
  members int;
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;

  select * into target from public.pairings where invite_code = upper(trim(p_code));
  if target.id is null then
    raise exception 'That invite code doesn''t exist' using errcode = 'no_data_found';
  end if;

  if exists (select 1 from public.pairing_members where pairing_id = target.id and user_id = auth.uid()) then
    return target.id;
  end if;

  select count(*) into members from public.pairing_members where pairing_id = target.id;
  if target.is_solo or members >= 2 then
    raise exception 'That pairing is already full' using errcode = 'check_violation';
  end if;

  insert into public.pairing_members (pairing_id, user_id) values (target.id, auth.uid());
  return target.id;
end;
$$;

grant execute on function public.create_pairing(text, text, text) to authenticated;
grant execute on function public.join_pairing(text) to authenticated;

-- ---------------------------------------------------------------------------------------------
-- Row level security
-- ---------------------------------------------------------------------------------------------

alter table public.profiles        enable row level security;
alter table public.pairings        enable row level security;
alter table public.pairing_members enable row level security;
alter table public.checkins        enable row level security;
alter table public.comments        enable row level security;
alter table public.reactions       enable row level security;

drop policy if exists "profiles: read self and partners" on public.profiles;
create policy "profiles: read self and partners" on public.profiles
  for select to authenticated
  using (id = auth.uid() or public.shares_pairing_with(id));

drop policy if exists "profiles: write self" on public.profiles;
create policy "profiles: write self" on public.profiles
  for insert to authenticated with check (id = auth.uid());

drop policy if exists "profiles: update self" on public.profiles;
create policy "profiles: update self" on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- Pairings are created through create_pairing(), so there is no insert policy.
drop policy if exists "pairings: members read" on public.pairings;
create policy "pairings: members read" on public.pairings
  for select to authenticated using (public.is_member(id));

drop policy if exists "pairings: members update" on public.pairings;
create policy "pairings: members update" on public.pairings
  for update to authenticated using (public.is_member(id)) with check (public.is_member(id));

-- Membership is created through the RPCs. Members can see each other and leave.
drop policy if exists "members: read" on public.pairing_members;
create policy "members: read" on public.pairing_members
  for select to authenticated using (public.is_member(pairing_id));

drop policy if exists "members: leave" on public.pairing_members;
create policy "members: leave" on public.pairing_members
  for delete to authenticated using (user_id = auth.uid());

drop policy if exists "checkins: members read" on public.checkins;
create policy "checkins: members read" on public.checkins
  for select to authenticated using (public.is_member(pairing_id));

drop policy if exists "checkins: insert own" on public.checkins;
create policy "checkins: insert own" on public.checkins
  for insert to authenticated
  with check (user_id = auth.uid() and public.is_member(pairing_id));

drop policy if exists "comments: members read" on public.comments;
create policy "comments: members read" on public.comments
  for select to authenticated using (public.is_member(pairing_id));

drop policy if exists "comments: insert own" on public.comments;
create policy "comments: insert own" on public.comments
  for insert to authenticated
  with check (author_id = auth.uid() and public.is_member(pairing_id));

drop policy if exists "reactions: members read" on public.reactions;
create policy "reactions: members read" on public.reactions
  for select to authenticated using (public.is_member(pairing_id));

drop policy if exists "reactions: insert own" on public.reactions;
create policy "reactions: insert own" on public.reactions
  for insert to authenticated
  with check (sender_id = auth.uid() and public.is_member(pairing_id));

-- ---------------------------------------------------------------------------------------------
-- Realtime: partner check-ins, comments, and the partner joining arrive live.
-- ---------------------------------------------------------------------------------------------

do $$
begin
  begin
    alter publication supabase_realtime add table public.checkins;
  exception when duplicate_object then null;
  end;
  begin
    alter publication supabase_realtime add table public.comments;
  exception when duplicate_object then null;
  end;
  begin
    alter publication supabase_realtime add table public.pairing_members;
  exception when duplicate_object then null;
  end;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- Storage: check-in photos, private, at proofs/<pairing_id>/<user_id>/<proof_id>.jpg
-- ---------------------------------------------------------------------------------------------

insert into storage.buckets (id, name, public)
values ('proofs', 'proofs', false)
on conflict (id) do nothing;

drop policy if exists "proofs: members read" on storage.objects;
create policy "proofs: members read" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'proofs'
    and public.is_member(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists "proofs: upload own" on storage.objects;
create policy "proofs: upload own" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'proofs'
    and public.is_member(((storage.foldername(name))[1])::uuid)
    and (storage.foldername(name))[2] = auth.uid()::text
  );
