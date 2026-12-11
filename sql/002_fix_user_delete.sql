-- =====================================================================
-- 002 — 사용자 삭제가 "Database error deleting user"로 막히는 문제 수정 (2026-12-11)
-- 원인: 접속 기록(access_log)과 승인자(profiles.approved_by)가 사용자 계정을
--       '삭제 불가'로 참조하고 있었음
-- 수정: 사용자를 지우면 접속 기록은 남기고 사용자 칸만 비움(NULL), 승인자 칸도 비움
-- 야장 기록(records)이 있는 사용자는 일부러 계속 삭제를 막습니다 — 조사 자료 보호
-- SQL Editor에 붙여넣고 Run. 여러 번 실행해도 안전합니다.
-- =====================================================================
alter table public.access_log alter column user_id drop not null;
alter table public.access_log drop constraint if exists access_log_user_id_fkey;
alter table public.access_log add constraint access_log_user_id_fkey
  foreign key (user_id) references auth.users(id) on delete set null;

alter table public.profiles drop constraint if exists profiles_approved_by_fkey;
alter table public.profiles add constraint profiles_approved_by_fkey
  foreign key (approved_by) references auth.users(id) on delete set null;
