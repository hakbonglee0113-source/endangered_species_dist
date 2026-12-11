/* 멸종위기종 전자야장 — 서버(Supabase) 연결 설정
   Supabase 대시보드 > Project Settings > API Keys(또는 API)에서 복사해 붙여넣으세요.
   - supabaseUrl : Project URL (예: https://abcdefghijkl.supabase.co)
   - supabaseKey : publishable 키(sb_publishable_...) 또는 anon(public) 키
     ※ secret 키·service_role 키는 절대 넣지 마세요 (이 파일은 누구나 볼 수 있습니다)
   이 파일은 앱이 온라인일 때마다 새로 읽으므로, 값을 바꿔 올리면 다음 실행부터 반영됩니다. */
window.ES_CONFIG = {
  supabaseUrl: 'https://ouvorfgttofjbwmkcmav.supabase.co',
  supabaseKey: 'sb_publishable_qT_ZPO84rEx-99Ny6CYCEA_QSrcdqXi',
  photoBucket: 'photos'
};
