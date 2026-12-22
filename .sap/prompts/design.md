### 이번 과제

기능 PRD `docs/prd/f-3-token-refresh.md` 가 정본이다(셸이 본문을 주입한다). 수용 기준 ID(AC-1 ~ AC-12)를 그대로 ACCEPTANCE_IDS 로 쓴다.
AC-6(dev 백엔드 실물 확인)은 파이프라인 안에서 확인할 수 없다 — `[사실]` 줄로 적는다.
PRD 10절의 미결 3개는 각각 `[결정]` 줄로 올린다.
F-1(`docs/prd/f-1-login.md`) · F-2(`docs/prd/f-2-team-pick.md`)는 이미 구현돼 있다. 두 PRD 10절의 결정은 그대로다. 바뀌는 것은 하나 — 목록 401 에서 곧바로 로그아웃하던 것이 갱신을 먼저 시도하고 거절됐을 때만 로그아웃한다.

### 이 저장소

- Flutter 앱(패키지 이름 `hymn_app`). 서버는 별도 리포 hymn 의 FastAPI 백엔드이고, 그 소스는 ADD_DIRS 로 **읽기 전용**으로 열려 있다: `/Users/ijinseong/Documents/hymn/backend/src`. 응답 계약(필드 이름 · 상태 코드 · detail 문구)은 거기서 확인하고 `코드확인` 으로 인용한다. 서버는 고치지 않는다
- HTTP 는 `package:http`, 호출은 `lib/data/api_client.dart` 의 `ApiClient` 하나를 거친다. 토큰 저장은 `lib/data/token_storage.dart` 의 `TokenStorage` 인터페이스다(M2, 이미 있음)
- `.env.*` 는 git 에 없어 worktree 에 없다. 읽으려 하지 말고, API 주소는 생성자 주입으로 테스트한다
- **의존성 추가 금지** — `pubspec.yaml` · `pubspec.lock` 은 보호 파일이다. 상태 관리 · 라우팅 패키지 없이 지금 코드의 방식(StatefulWidget · Navigator)으로 설계한다
- 구버전 앱(우리 교회 태블릿)은 다른 applicationId 로 따로 있다. 이 리포의 변경은 그 앱에 닿지 않는다
