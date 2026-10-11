# KEY011E397 · 편집 팝업 Enter/Esc 실물 키보드 확인

- 설치된00.03.10(314), 소스157c3beb529650cdec3c2f69bf585b4903a54b97. 현재 main은ace1c535e이며 앱 구현38파일과 동결 앱/실제 UI test bundle 실행파일 해시가 일치한다. 새 후보 빌드나 제품 수정은 없다.
- 기존 ‘포르쉐 바이브 최종’을 실제 저장/Home 저장한 후33파일과57/78큐91파일의 새 baseline을 보존했다. `original-save-events.json`, `preservation-before-manifest.json`.
- 동결 UI 하네스에서 별도 실제 영상과 통제 한글 자막을 준비했다. XCTest 첫 launch 때 container URL이 바뀌어 bundled sample로 fallback한39702는 제외했다. 새 경로를 읽어 다시 연39703은 실제 녹화/decoder ON·3행/F0–87이다.
- 물리 입력: 대표님은 실제 F2→Shift+→→Esc 뒤 같은 자막 입력을 ‘정상동작하네’로 확인했다. 회수한 로그에는 HID59/F2 편집 진입(12:24:33.212Z), next 팝업 Esc 취소2회(12:24:44.771Z/12:25:01.002Z), 같은 자막 ID·26글자·F6와 편집 대상 복귀가 있다. 같은 자막 재입력은 사용자 직접 관측 근거이며 문자 내용 자체의 로그 증거와 구분한다.
- Enter 추가 관측: next 팝업 확정2회(12:24:36.422Z/12:25:17.113Z), 같은 대상40글자 편집 복귀, 해당 key-up에서 편집 유지가 기록됐다. 다음 별도 Enter의12:25:20.250Z에만 편집 종료가 발생했다. 이번 입력은 물리 키보드이며 기존 합성 키 결과를 대체 증거로 쓰지 않았다.
- 남은 범위: 물리 Shift+← 방향 및 Enter 확정 직후 실제 문자 재입력은 이번 로그로 입증하지 않았다. 별도 프로젝트 화면에서 실제 취소/확정/편집 종료가 보인 범위만 판정한다.
- 기존314의24개 자동화 및58개 집중 소스 검사는 그대로 유효하지만 이 물리 조합의 대체 증거는 아니다. 제품 소스 수정은 관측 실패를 확인한 뒤 소유자를 좁혀 진행한다.

- 사용자 입력 대기 중 자동화 도구를 quit39704/exit0으로 종료했다. exact RemoteControl selector1/1 PASS는 준비/조작 도구 실행 증거이며 물리 키 조합의 PASS가 아니다. 테스트 teardown으로 앱도 종료된 것을 native screenshot에서 확인하여 동일 fixture와 진단 옵션을 devicectl로 독립 재실행했다. 이후 검증 화면과 입력 로그를 유지한다. 다음 재개는 `progress.json`과 실제 입력 로그를 먼저 읽는다.

- 후속 복귀: 사용자 확인 후 같은 동결 하네스를 새 결과 번들로 열어 복귀 조작에만 사용했다. 앱은 진단 환경변수 없이 devicectl로 정상 재실행하고 실제 최근 프로젝트 카드의 ‘포르쉐 바이브 최종’을 열었다. 최신 저장 위치는F42663/107669·11:51,505표시행이다. 과거F41015를 강제로 적용하지 않았으며 원본 문서를 백업으로 덮어쓰지 않았다. `restored-original.png`, `normal-restore-launch.json`.
- 복귀 하네스는quit39707/exit0, exact `TaptionUITests/RemoteControlUITests/testRemoteControlSession()` 1/1 PASS·실패/스킵/누락0. 종료 후 같은 원래 프로젝트 화면이 유지됐다. `ui-restore314-selector-verdict.json`, `after-runner-exit.png`. 이1개 테스트는 복귀 조작 하네스 실행 증거다.
- 최종 보존: 57/78큐91파일은 바이트 동일하다. 원래 프로젝트는 대기 중 편집으로 save generation49→55·플레이헤드41015→42663, 기존 자막5개 문구/일부 프레임 변경·ID1개 교체가 있어 전체 바이트 동일로 판정하지 않았다. 나머지483개 문구/프레임과 FPS60000/1001·107669프레임·223클립·222컷·프로젝트 그래프는 동일하다. 자막 총489개/표시505행의 최신 저장본을 유지하고 전후 회수본을 둘 다 보존했다. save journal·poster·파형 캐시 갱신은 별도로 분리했다. `preservation-classification.json`.
- 판정 근거: `physical-input-verdict.json`은 사용자 관측과 실제 이벤트를 분리한다. 원본 프로젝트에 시험 키를 보내거나 이전 백업을 덮어쓴 작업은 없다. 앱 소스/버전 변경, TestFlight 업로드는 없다.
