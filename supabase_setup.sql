-- =====================================================================
-- 멸종위기종 전자야장 — Supabase 서버 설정 (v1.5)
-- Supabase 대시보드 > SQL Editor > New query 에 전체를 붙여넣고 Run.
-- 여러 번 실행해도 안전합니다(이미 있으면 건너뜀/갱신).
-- =====================================================================

-- 1) 조사자 프로필 (가입하면 자동 생성, 기본값 = 승인 대기) ---------------
create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  email       text not null,
  name        text,
  org         text,
  role        text not null default 'surveyor' check (role in ('surveyor', 'admin')),
  status      text not null default 'pending'  check (status in ('pending', 'approved', 'rejected')),
  created_at  timestamptz not null default now(),
  approved_at timestamptz,
  approved_by uuid references auth.users(id) on delete set null
);

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, email, name, org)
  values (new.id, new.email, new.raw_user_meta_data ->> 'name', new.raw_user_meta_data ->> 'org')
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- 권한 판정 함수 (RLS 정책에서 사용)
create or replace function public.is_approved() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and status = 'approved');
$$;
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin' and status = 'approved');
$$;

alter table public.profiles enable row level security;
drop policy if exists "profiles_select" on public.profiles;
create policy "profiles_select" on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select public.is_admin()));
drop policy if exists "profiles_admin_update" on public.profiles;
create policy "profiles_admin_update" on public.profiles for update to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
-- 조사자는 자기 승인 상태·역할을 바꿀 수 없음 (update 정책이 관리자 전용)

-- 2) 야장 기록 --------------------------------------------------------
create table if not exists public.records (
  id                text primary key,                 -- 앱이 만든 기록 ID
  user_id           uuid not null default auth.uid() references auth.users(id),
  taxon             text not null,                    -- plant / insect / bird (제약 없음 — 분류군 추가 시 SQL 수정 불필요)
  rev               integer not null default 1,       -- 수정 차수
  species           text,
  survey_date       date,
  registry_version  text,
  data              jsonb not null,                   -- 기록 전체(입력값·표준값·검증·작성시간). 사진은 Storage 경로
  deleted           boolean not null default false,   -- 삭제 표시(실제 행은 보존)
  created_at        timestamptz,
  updated_at        timestamptz,
  server_updated_at timestamptz not null default now()
);
create index if not exists records_user_sync_idx on public.records (user_id, server_updated_at);

-- 수정 이력 (수정·삭제 직전 상태를 자동 보관 — 감사·증빙용)
create table if not exists public.records_history (
  hist_id           bigint generated always as identity primary key,
  id                text not null,
  user_id           uuid,
  rev               integer,
  data              jsonb,
  deleted           boolean,
  server_updated_at timestamptz,
  archived_at       timestamptz not null default now(),
  archived_by       uuid default auth.uid()
);
create index if not exists records_history_id_idx on public.records_history (id);

create or replace function public.records_before_write()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  new.server_updated_at := clock_timestamp();
  if tg_op = 'UPDATE' then
    insert into public.records_history (id, user_id, rev, data, deleted, server_updated_at)
    values (old.id, old.user_id, old.rev, old.data, old.deleted, old.server_updated_at);
    new.user_id := old.user_id;                 -- 소유자 변경 불가
    new.rev := greatest(new.rev, old.rev + 1);  -- 수정 차수는 항상 증가
  end if;
  return new;
end $$;
drop trigger if exists records_before_write on public.records;
create trigger records_before_write before insert or update on public.records
  for each row execute function public.records_before_write();

alter table public.records enable row level security;
drop policy if exists "records_select" on public.records;
create policy "records_select" on public.records for select to authenticated
  using ((user_id = (select auth.uid()) and (select public.is_approved())) or (select public.is_admin()));
drop policy if exists "records_insert" on public.records;
create policy "records_insert" on public.records for insert to authenticated
  with check (user_id = (select auth.uid()) and (select public.is_approved()));
drop policy if exists "records_update" on public.records;
create policy "records_update" on public.records for update to authenticated
  using (user_id = (select auth.uid()) and (select public.is_approved()))
  with check (user_id = (select auth.uid()) and (select public.is_approved()));
-- 행 삭제(delete) 정책 없음: 앱은 deleted=true 표시만 함

alter table public.records_history enable row level security;
drop policy if exists "history_select" on public.records_history;
create policy "history_select" on public.records_history for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));

-- 3) 접속·작업 기록 (로그인·로그아웃·동기화·승인 등) ---------------------
create table if not exists public.access_log (
  id          bigint generated always as identity primary key,
  user_id     uuid default auth.uid() references auth.users(id) on delete set null,   -- 사용자를 지워도 기록은 남김
  at          timestamptz not null default now(),   -- 기기에서 발생한 시각
  action      text not null,
  device_id   text,
  app_version text,
  detail      jsonb,
  logged_at   timestamptz not null default now()    -- 서버 도착 시각
);
alter table public.access_log enable row level security;
drop policy if exists "log_insert" on public.access_log;
create policy "log_insert" on public.access_log for insert to authenticated
  with check (user_id = (select auth.uid()));
drop policy if exists "log_select" on public.access_log;
create policy "log_select" on public.access_log for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));

-- 4) 테이블 권한 (Data API) ------------------------------------------
grant select, update on public.profiles to authenticated;
grant select, insert, update on public.records to authenticated;
grant select on public.records_history to authenticated;
grant select, insert on public.access_log to authenticated;
grant execute on function public.is_approved(), public.is_admin() to authenticated;

-- 5) 사진·약도 저장소 (비공개 버킷, 사용자별 폴더) -------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', false, 10485760, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists "photos_insert" on storage.objects;
create policy "photos_insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = (select auth.uid())::text and (select public.is_approved()));
drop policy if exists "photos_update" on storage.objects;
create policy "photos_update" on storage.objects for update to authenticated
  using (bucket_id = 'photos' and (storage.foldername(name))[1] = (select auth.uid())::text and (select public.is_approved()))
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = (select auth.uid())::text and (select public.is_approved()));
drop policy if exists "photos_select" on storage.objects;
create policy "photos_select" on storage.objects for select to authenticated
  using (bucket_id = 'photos' and (((storage.foldername(name))[1] = (select auth.uid())::text and (select public.is_approved())) or (select public.is_admin())));

-- 야장 기록이 있는 사용자는 삭제가 막힘(records.user_id) — 조사 자료 보호. 사용을 막으려면 '승인 취소' 또는 '반려'

-- (이미 설치된 프로젝트용) 사용자 삭제 수정 — sql/002_fix_user_delete.sql 과 같음
alter table public.access_log alter column user_id drop not null;
alter table public.access_log drop constraint if exists access_log_user_id_fkey;
alter table public.access_log add constraint access_log_user_id_fkey
  foreign key (user_id) references auth.users(id) on delete set null;
alter table public.profiles drop constraint if exists profiles_approved_by_fkey;
alter table public.profiles add constraint profiles_approved_by_fkey
  foreign key (approved_by) references auth.users(id) on delete set null;

-- =====================================================================
-- 6) 첫 관리자 지정 — 앱에서 본인 계정으로 '신규가입'을 마친 뒤, 이메일을 바꿔 실행
-- =====================================================================
-- update public.profiles set role = 'admin', status = 'approved', approved_at = now()
--  where email = 'admin@example.com';

-- (참고) 대시보드에서 직접 승인하려면: Table Editor > profiles > status 를 approved 로 변경
-- (참고) 승인 대기 목록: select email, name, org, created_at from public.profiles where status = 'pending' order by created_at;
