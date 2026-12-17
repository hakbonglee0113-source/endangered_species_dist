# Supabase 서버 연결 안내 (v1.5)

전자야장은 v1.5부터 **로그인 후 사용**하고, 야장을 **휴대폰(기기)과 Supabase 서버에 함께 저장**합니다.

- 처음 한 번 로그인하면, 그 기기에서는 인터넷이 없어도 앱을 바로 쓸 수 있습니다.
- 야장은 기기에 먼저 저장되고, 인터넷이 연결되면 자동으로 서버에 올라갑니다.
- 다른 기기에서 같은 계정으로 로그인하면 내 기록을 내려받습니다.
- 신규가입 → (이메일 인증) → **관리자 승인** 후에만 사용할 수 있습니다.
- 조사자는 자기 기록만, 관리자는 모든 조사자의 기록을 볼 수 있습니다.

## 1. 데이터베이스 준비 (5분)
1. Supabase 대시보드에서 프로젝트를 엽니다.
2. 왼쪽 메뉴 **SQL Editor → New query**에 `supabase_setup.sql` 내용을 전부 붙여넣고 **Run**을 누릅니다.
3. 아래 항목이 만들어집니다.

| 이름 | 종류 | 내용 |
|---|---|---|
| `profiles` | 테이블 | 조사자 이메일·성명·소속·역할(surveyor/admin)·승인 상태(pending/approved/rejected) |
| `records` | 테이블 | 야장 기록(입력값·표준값·검증 결과·작성 시간). 사진은 Storage 경로만 저장 |
| `records_history` | 테이블 | 기록이 수정·삭제되기 직전 상태를 자동 보관 (감사·증빙용) |
| `access_log` | 테이블 | 로그인·로그아웃·동기화·승인·비밀번호 재설정 기록 |
| `photos` | Storage 버킷 (비공개) | 현장 사진·약도. 조사자별 폴더 |

접근 규칙(RLS):
- 승인되지 않은 계정은 어떤 기록도 읽거나 쓸 수 없습니다.
- 조사자는 자기 기록과 사진만 읽고 쓸 수 있습니다.
- 관리자는 모든 기록·사진·접속 기록을 읽을 수 있습니다. 다만 다른 사람의 기록을 고칠 수는 없습니다.
- 승인 상태와 역할은 관리자만 바꿀 수 있습니다.

## 2. 로그인 설정
**Authentication → URL Configuration**
- **Site URL**: 앱 주소 (예: `https://아이디.github.io/저장소이름/`)
- **Redirect URLs**: 같은 주소를 추가합니다. 인증 메일과 비밀번호 재설정 메일의 링크가 이 주소로 돌아옵니다.

**Authentication → Sign In / Providers → Email**
- Email 로그인 **켜기**
- **Confirm email 켜기 (권장)**: 가입한 이메일이 본인 것인지 확인합니다. 비밀번호 찾기 메일이 엉뚱한 곳으로 가지 않게 해 줍니다.
- 최소 비밀번호 길이: 8 (앱도 8자 이상을 요구합니다)

## 3. 메일 발송 설정 (실제 조사자를 받기 전에 필수)
Supabase 기본 메일 서버는 테스트용입니다. 프로젝트 팀원 주소로만 보내고, 시간당 몇 통으로 제한됩니다. 이 상태로는 조사자가 가입 인증 메일이나 비밀번호 재설정 메일을 받지 못합니다.

1. 메일 발송 서비스(예: Resend, Brevo, 기관 메일 서버 등)의 SMTP 정보를 준비합니다.
2. **Authentication → Emails → SMTP Settings**에서 **Enable custom SMTP**를 켜고 정보를 입력합니다.
3. **Authentication → Rate Limits**에서 시간당 메일 발송 한도를 필요한 만큼 올립니다.
4. (선택) **Authentication → Emails → Templates**에서 메일 문구를 한국어로 바꿉니다.

## 4. 앱에 서버 주소 넣기
1. **Project Settings → API Keys**(또는 API)에서 두 값을 복사합니다.
   - Project URL (예: `https://abcdefghijkl.supabase.co`)
   - **publishable 키**(`sb_publishable_...`) 또는 **anon(public) 키**
2. 저장소의 `config.js`를 열어 붙여넣습니다.
   ```js
   window.ES_CONFIG = {
     supabaseUrl: 'https://abcdefghijkl.supabase.co',
     supabaseKey: 'sb_publishable_xxxxxxxx',
     photoBucket: 'photos'
   };
   ```
   - 공개 키는 앱에 드러나도 괜찮습니다. 데이터는 1단계의 접근 규칙(RLS)이 지킵니다.
   - **secret 키나 service_role 키는 절대 넣지 마세요.**
3. GitHub에 올립니다. `config.js`는 앱이 온라인일 때마다 새로 읽으므로, 다음 실행부터 반영됩니다.

## 5. 첫 관리자 만들기
1. 앱을 열고 **신규가입**으로 본인 계정을 만듭니다. 인증 메일의 링크도 눌러 둡니다.
2. SQL Editor에서 이메일을 바꿔 실행합니다.
   ```sql
   update public.profiles set role = 'admin', status = 'approved', approved_at = now()
    where email = '본인@이메일';
   ```
3. 앱에서 **승인 여부 다시 확인**을 누르면 바로 사용할 수 있습니다.

## 6. 조사자 승인하기
- **앱에서**: ☰ 메뉴 → 설정·백업 → 계정 → **조사자 가입 승인 · 관리** → 승인 / 반려 / 승인 취소
- **대시보드에서**: Table Editor → `profiles` → `status`를 `approved`로 변경
- 새 가입 알림은 자동으로 오지 않습니다. 앱의 승인 화면에서 대기 인원을 확인하세요.

## 6-1. 사용자 삭제
- Authentication → Users → 사용자 선택 → Delete user
- **야장 기록이 있는 사용자는 삭제되지 않습니다**(조사 자료 보호). 앱 사용만 막으려면 앱의 **승인 취소**나 **반려**를 쓰세요.
- 접속 기록은 남고, 사용자 칸만 비워집니다.
- "Database error deleting user"가 나오면 `sql/002_fix_user_delete.sql`을 실행했는지 확인하세요(2026-12-11 이전 설치).

## 데이터베이스 수정 기록 (`sql/` 폴더)
| 파일 | 날짜 | 내용 |
|---|---|---|
| `supabase_setup.sql` | 2026-12-09 | 최초 설치 (최신 수정 포함) |
| `sql/002_fix_user_delete.sql` | 2026-12-11 | 사용자 삭제가 막히던 문제 수정 |
| (없음) | 2026-12-17 | v2.5.5 조류 야장·작성 효율 항목 추가 — 기록은 `records.data`(jsonb)에 들어가므로 **SQL 실행 불필요** |

## 7. 자료 보기
- **앱(관리자)**: 조사자 가입 승인 · 관리 → **전체 조사자 기록 내려받기**(표준 패키지 JSON, 조사자 계정 정보 포함)
- **대시보드**:
  - Table Editor → `records` (`data` 열에 기록 전체)
  - `access_log` (접속·작업 기록)
  - `records_history` (수정 이력)
  - Storage → `photos`

## 알아 둘 점
- **iPhone 홈 화면 앱**: 메일 링크는 Safari에서 열립니다. 비밀번호를 Safari에서 바꾼 뒤, 홈 화면 앱에서 새 비밀번호로 로그인하세요.
- **로그아웃해도 기기의 기록은 남습니다.** 다음에 같은 계정으로 로그인하면 다시 보이고, 다른 계정에는 보이지 않습니다.
  - 올라가지 않은 기록이 있으면 로그아웃 전에 알려 줍니다.
- **기존 기록**: v1.5 이전에 계정 없이 저장한 야장은 첫 로그인 때 "내 기록으로 올릴까요?"라고 한 번 묻습니다.
- **같은 기록을 두 기기에서 동시에 고치면** 나중에 올라간 쪽이 남습니다. 앞의 내용은 `records_history`에 보관됩니다.
- **기록 삭제**: 앱에서 지우면 서버에는 삭제 표시(`deleted = true`)만 하고 행은 보존합니다. 다른 기기에서도 지워집니다.
- 멸종위기종 **출현 좌표가 포함**되므로, 관리자 계정은 꼭 필요한 사람에게만 주세요.
