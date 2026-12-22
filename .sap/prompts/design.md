### 이번 과제

기능 PRD `docs/prd/f-4-style.md` 가 정본이다(셸이 본문을 주입한다). 수용 기준 ID(AC-1 ~ AC-9)를 그대로 ACCEPTANCE_IDS 로 쓴다.
AC-9(캡처 · 좁은 화면 실물 확인)는 파이프라인 안에서 확인할 수 없다 — `[사실]` 줄로 적는다.
색 · 글자 크기 · 둥글기 값은 PRD 4절에서 이미 결정됐다. 다시 `[결정]` 으로 올리지 않는다.
바꾸는 곳은 `lib/theme/` · `lib/widgets/` · `lib/screens/root_screen.dart` 의 하단 탭이다. 문구 · 배치 · 동작은 바꾸지 않는다. PRD 6절은 다음 과제(D2)이므로 손대지 않는다.
글꼴 파일과 `pubspec.yaml` 등록은 이미 돼 있다. 테마에서 `fontFamily: 'Pretendard'` 만 쓴다.
기존 테스트의 기대값은 바꾸지 않는다(AC-8). 새 테스트는 색 · 글자 · 모양의 값을 단언한다.

### 이 저장소

- Flutter 앱(패키지 이름 `hymn_app`). 서버는 별도 리포 hymn 의 FastAPI 백엔드이고, 그 소스는 ADD_DIRS 로 **읽기 전용**으로 열려 있다: `/Users/ijinseong/Documents/hymn/backend/src`. 응답 계약(필드 이름 · 상태 코드 · detail 문구)은 거기서 확인하고 `코드확인` 으로 인용한다. 서버는 고치지 않는다
- HTTP 는 `package:http`, 호출은 `lib/data/api_client.dart` 의 `ApiClient` 하나를 거친다. 토큰 저장은 `lib/data/token_storage.dart` 의 `TokenStorage` 인터페이스다(M2, 이미 있음)
- `.env.*` 는 git 에 없어 worktree 에 없다. 읽으려 하지 말고, API 주소는 생성자 주입으로 테스트한다
- **의존성 추가 금지** — `pubspec.yaml` · `pubspec.lock` 은 보호 파일이다. 상태 관리 · 라우팅 패키지 없이 지금 코드의 방식(StatefulWidget · Navigator)으로 설계한다
- 구버전 앱(우리 교회 태블릿)은 다른 applicationId 로 따로 있다. 이 리포의 변경은 그 앱에 닿지 않는다
