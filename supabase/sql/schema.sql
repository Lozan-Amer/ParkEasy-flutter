-- ParkEasy: the whole database, for a new and empty Supabase project.
-- Run once, in this order: schema.sql, then community_score.sql.
--
-- The structure is the one of the web prototype. Access is decided by
-- row-level security: the app has only the public (publishable) key.

begin;

-- ---------------------------------------------------------------- tables

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text,
  avatar_url text,
  score integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create type public.parking_payment_type as enum
  ('free', 'metered', 'paid_lot', 'private');

create table public.parking_spots (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  latitude double precision not null,
  longitude double precision not null,
  note text,
  payment_type public.parking_payment_type not null default 'free',
  duration_minutes integer not null default 15,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '15 minutes'),
  -- available | taken | cancelled | removed | expired
  status text not null default 'available',
  wrong_report_count integer not null default 0,
  removed_at timestamptz
);
create index idx_parking_active on public.parking_spots (expires_at)
  where status = 'available';

create table public.parking_comments (
  id uuid primary key default gen_random_uuid(),
  spot_id uuid not null references public.parking_spots (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  parent_id uuid references public.parking_comments (id) on delete cascade,
  content text not null check (char_length(content) between 1 and 500),
  created_at timestamptz not null default now()
);
create index idx_parking_comments_spot on public.parking_comments (spot_id);
create index idx_parking_comments_parent on public.parking_comments (parent_id);

create table public.spot_wrong_reports (
  id uuid primary key default gen_random_uuid(),
  spot_id uuid not null references public.parking_spots (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (spot_id, user_id)
);

create table public.parked_cars (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users (id) on delete cascade,
  latitude double precision not null,
  longitude double precision not null,
  note text,
  photo_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ------------------------------------------------------------- functions

-- Every new user gets a profile.
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, display_name, avatar_url)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name',
             new.raw_user_meta_data->>'name',
             split_part(new.email, '@', 1)),
    new.raw_user_meta_data->>'avatar_url'
  );
  return new;
end;
$$;

-- +10 for a report. The trigger that calls it is in community_score.sql.
create function public.award_score_on_report() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.profiles set score = score + 10, updated_at = now()
    where id = new.user_id;
  return new;
end;
$$;

-- One "wrong report" removes the spot from the map.
create function public.handle_wrong_report() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.parking_spots
    set wrong_report_count = wrong_report_count + 1,
        status = 'removed',
        removed_at = now()
    where id = new.spot_id;
  return new;
end;
$$;

create function public.update_updated_at_column() returns trigger
language plpgsql set search_path = public as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- FR-15: any logged-in driver may mark an active report as taken. It runs
-- with the owner's rights because row-level security lets a driver change
-- only their own reports; it can change nothing except this status.
create function public.mark_spot_taken(_spot_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  update public.parking_spots
    set status = 'taken', removed_at = now()
    where id = _spot_id and status = 'available' and expires_at > now();
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();
create trigger on_wrong_report_insert
  after insert on public.spot_wrong_reports
  for each row execute function public.handle_wrong_report();
create trigger update_parked_cars_updated_at
  before update on public.parked_cars
  for each row execute function public.update_updated_at_column();

revoke all on function
  public.handle_new_user(), public.award_score_on_report(),
  public.handle_wrong_report(), public.update_updated_at_column(),
  public.mark_spot_taken(uuid)
  from public, anon, authenticated;
grant execute on function public.mark_spot_taken(uuid) to authenticated;

-- ---------------------------------------------------------------- access

-- Written out, because new Supabase projects may not give the API access to
-- new tables by default. A visitor who is not logged in gets nothing.
revoke all on public.profiles, public.parking_spots, public.parking_comments,
  public.spot_wrong_reports, public.parked_cars from anon, authenticated;
grant select on public.profiles to authenticated;
grant select, insert, update on public.parking_spots to authenticated;
grant select, insert, delete on public.parking_comments to authenticated;
grant select, insert on public.spot_wrong_reports to authenticated;
grant select, insert, update, delete on public.parked_cars to authenticated;
grant all on public.profiles, public.parking_spots, public.parking_comments,
  public.spot_wrong_reports, public.parked_cars to service_role;

alter table public.profiles enable row level security;
alter table public.parking_spots enable row level security;
alter table public.parking_comments enable row level security;
alter table public.spot_wrong_reports enable row level security;
alter table public.parked_cars enable row level security;

create policy "Profiles viewable by authenticated" on public.profiles
  for select to authenticated using (true);
create policy "Users can insert own profile" on public.profiles
  for insert to authenticated with check (auth.uid() = id);
create policy "Users can update own profile" on public.profiles
  for update to authenticated using (auth.uid() = id);

create policy "Spots viewable by authenticated" on public.parking_spots
  for select to authenticated using (true);
create policy "Users report own spots" on public.parking_spots
  for insert to authenticated with check (auth.uid() = user_id);
create policy "Users update own spots" on public.parking_spots
  for update to authenticated using (auth.uid() = user_id);

create policy "Comments viewable by authenticated" on public.parking_comments
  for select to authenticated using (true);
create policy "Users add own comments" on public.parking_comments
  for insert to authenticated with check (auth.uid() = user_id);
create policy "Users delete own comments" on public.parking_comments
  for delete to authenticated using (auth.uid() = user_id);

create policy "Wrong reports viewable by authenticated"
  on public.spot_wrong_reports
  for select to authenticated using (true);
create policy "Users add own wrong reports" on public.spot_wrong_reports
  for insert to authenticated with check (auth.uid() = user_id);

create policy "Users view own parked car" on public.parked_cars
  for select to authenticated using (auth.uid() = user_id);
create policy "Users insert own parked car" on public.parked_cars
  for insert to authenticated with check (auth.uid() = user_id);
create policy "Users update own parked car" on public.parked_cars
  for update to authenticated using (auth.uid() = user_id);
create policy "Users delete own parked car" on public.parked_cars
  for delete to authenticated using (auth.uid() = user_id);

-- --------------------------------------- photos of "my car" (private)

insert into storage.buckets (id, name, public)
  values ('parked-cars', 'parked-cars', false);

-- Each driver has a folder with their own user id.
create policy "Users view own parked car photos" on storage.objects
  for select to authenticated using (bucket_id = 'parked-cars'
    and (storage.foldername(name))[1] = auth.uid()::text);
create policy "Users upload own parked car photos" on storage.objects
  for insert to authenticated with check (bucket_id = 'parked-cars'
    and (storage.foldername(name))[1] = auth.uid()::text);
create policy "Users update own parked car photos" on storage.objects
  for update to authenticated using (bucket_id = 'parked-cars'
    and (storage.foldername(name))[1] = auth.uid()::text);
create policy "Users delete own parked car photos" on storage.objects
  for delete to authenticated using (bucket_id = 'parked-cars'
    and (storage.foldername(name))[1] = auth.uid()::text);

commit;
