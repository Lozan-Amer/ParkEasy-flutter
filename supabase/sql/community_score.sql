-- Feature 9: community score (FR-18, FR-26, NFR-15).
-- Changes only the rules of the score. It does not change existing scores
-- and can be run more than once.

begin;

-- 1. One report gives 10 points. The prototype had two triggers that call
--    the same function, so a report gave 20.
drop trigger if exists on_parking_spot_reported on public.parking_spots;
drop trigger if exists award_score_after_parking_report on public.parking_spots;
create trigger award_score_after_parking_report
  after insert on public.parking_spots
  for each row execute function public.award_score_on_report();

-- 2. NFR-15: only the server changes the score. A driver may change the
--    name and the picture of their own profile (row-level security), and
--    nothing else.
revoke insert, update on public.profiles from public, anon, authenticated;
grant insert (id, display_name, avatar_url) on public.profiles to authenticated;
grant update (display_name, avatar_url, updated_at) on public.profiles to authenticated;

-- 3. FR-26: cancelling a report takes its 10 points back, so reporting and
--    cancelling again and again does not collect points.
create or replace function public.remove_score_on_cancel()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.profiles
    set score = greatest(score - 10, 0), updated_at = now()
    where id = new.user_id;
  return new;
end;
$$;

revoke all on function public.remove_score_on_cancel() from public, anon, authenticated;

drop trigger if exists remove_score_after_cancel on public.parking_spots;
create trigger remove_score_after_cancel
  after update of status on public.parking_spots
  for each row
  when (old.status = 'available' and new.status = 'cancelled')
  execute function public.remove_score_on_cancel();

commit;
