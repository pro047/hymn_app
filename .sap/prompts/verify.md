### 이 저장소의 테스트 환경

- 테스트는 `test/` 아래 `*_test.dart` 다(`flutter_test`). 기존: `test/data/api_client_test.dart` · `scores_api_test.dart` · `token_storage_test.dart`
- HTTP 는 `package:http/testing.dart` 의 `MockClient` 로 가짜 응답을 준다 — 실제 네트워크를 부르지 않는다
- 토큰 저장소 가짜는 `test/support/fake_token_storage.dart` 를 쓴다. 실제 보안 저장소가 필요하면 `FlutterSecureStorage.setMockInitialValues` 를 쓴다
- 화면 동작(AC 의 화면 이동 · 문구 · 버튼)은 위젯 테스트(`testWidgets` · `pumpWidget`)로 확인한다. 화면이 `ApiClient` · `TokenStorage` 를 주입받을 수 있어야 테스트가 된다 — 설계가 정한 주입 지점을 따른다
- **네 테스트 파일은 `flutter analyze --no-fatal-infos` 를 통과해야 한다.** 검증 목록에 들어 있고, 구현은 테스트 파일을 못 고친다
- 실기기 · 보안 저장소 실물 · dev 백엔드는 돌릴 수 없다 — 사람 체크리스트로 넘긴다
