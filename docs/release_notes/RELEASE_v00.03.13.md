# Taption 00.03.13 (317)

- Release app version: `00.03.13`
- Document version: `00.03.13-ios`
- App build number: `317`
- Request: `FCK012R417`. FilmCraft 참고 기능 네 가지를 소스·시뮬레이터에서 검증하고 main 및 Internal TestFlight에 전달한다.
- Delivery scope: main의 동결된 후보 소스로 archive/export/upload, ASC processing과 기존 Internal 그룹/테스터 가시성을 확인한다. TestFlight client 설치·실기기 동작은 별도 gate다.

## Changes

- SRT 미리보기와 가져오기에 공유 디코더를 적용했다. UTF BOM/UTF-8, CP949/EUC-KR, Windows-1252를 엄격하게 구분하고 손상된 입력은 프로젝트 변경 전에 거부한다.
- 도움말에서 21개 편집 명령의 외부 키보드 조합을 변경·개별/전체 초기화하고 앱 설정에 버전 있는 override로 저장한다. 텍스트 편집·프로젝트 전용 키와 충돌하는 실행은 차단한다.
- 자막 입히기 영상 전체에 기본 끔 음량 표준화 옵션을 추가했다. 최종 편집 PCM의 LUFS·true peak를 측정해 균일 gain을 적용하고 인코딩 후 peak를 재측정한다. 초과 시 한 번 보정 재출력하며 이유를 완료 화면에 표시한다. Smart Cut 원본 복사에는 적용하지 않는다.
- WebVTT 자막 내보내기를 추가했다. 기존 SRT와 같은 자막 스냅샷·시간 규칙을 사용하고 화자 voice annotation, 한글·여러 줄·특수문자 escape를 지원한다. 프로젝트 형식과 SRT 설정은 유지한다.

## Evidence status

- iPad Pro M5·iPhone 17e iOS 27.0 시뮬레이터의 네 기능 통합 집중 검사 각 236/236 PASS·실패/스킵 0. 이후 WebM 표준화 OFF 시 불필요한 Opus 재디코딩을 막고 관련 AV1/WebM·음량·작업 검사 각 33/33 PASS·실패/스킵 0을 확인했다. 정확한 xcresult는 `test.md`의 FCK012R417과 `ios/Reports/FCK012R417/`에 기록한다.
- FFmpeg 독립 PCM oracle 대비 48 kHz LUFS/true-peak 오차를 검사하고, AAC 측정→gain→인코딩→재측정은 두 시뮬레이터에서 실행했다. Safari 시뮬레이터의 WebVTT cue 시각·빈 구간 표시를 확인했다. localization catalog, plist, Swift 구문, 변경 공백 검사 PASS.
- 버전 정적 검증 PASS 및 `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` exact 1/1 PASS·실패/스킵 0 (`ios/Reports/FCK012R417/test-317-checkpoint.xcresult`). 후보 앱 소스 커밋 `1abef49cd446df71bb4fa1671334a7490358666f`는 main 원격 SHA와 일치했고, 317 아카이브/IPA 안의 provenance에서도 읽혔다. Archive/export/upload exit 0, IPA 깊은 Apple Distribution 서명 검증 PASS.
- ASC 빌드 317은 `VALID`·`IN_BETA_TESTING`. 기존 Internal 그룹의 빌드 목록에 연결됐고 테스터 1명을 API에서 읽었다. `ios/Reports/FCK012R417/archive-readback.json`, `asc-build317.json`, `asc-group317.json`에 증거를 남겼다. 이 결과 문서의 후속 커밋은 앱 소스 커밋과 구분한다.

## Candidate-specific unproved gates

- 실제 iPad TestFlight client 설치·버전/소스 readback과 외부 키보드/IME/포커스, Files/provider의 SRT 입력·VTT 출력.
- 전체 실제 영상의 AAC·WebM/Opus 출력과 취소·백그라운드/재개, 청취 품질·발열·배터리. 시뮬레이터 수치나 단위 검사는 실기기 증거를 대신하지 않는다.
- 이전 후보에서 남은 컷·STT·프로젝트 저장 공간 등 `temp.md`의 별도 실기기/원본 gate는 이 네 기능 배포로 닫히지 않는다.
