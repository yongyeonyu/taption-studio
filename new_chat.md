# 새 채팅에서 이어갈 요청

FINALiER(코드명 Taption, iOS/iPadOS, `/Users/u_mo_c/Documents/taption studio`, `main`) 작업을 이어간다.
대표님께는 존댓말 한국어로 답하고, 정해야 할 것은 객관식(추천을 첫 번째)으로만 묻는다.

## 먼저 읽기
- `AGENTS.md` → 필요한 스킬만 `.agents/skills/*/SKILL.md`(이어가기: `taption-resume-work`).
- `docs/planning_queue/ACTION_ITEMS.md`가 미완료 작업의 정본이다(RB-002: 첫 유료 출시 계획).
- 직전 요청 보고서: `ios/Reports/REL1116ALL/result.md`(`ios/Reports/`는 git 무시 대상이라 이 Mac에만 있다).
- 이 프롬프트보다 현재 파일이 우선한다. 시작할 때 `git status --short --branch`,
  `git log --oneline -5`, `ios/Taption/Core/Common/AppVersion.swift`를 직접 확인한다.

## 현재 상태(작성 시점)
- 출시 결정: 첫 유료 출시는 **iPad 전용, US$14.99 일회성 구매**(인앱 결제·구독 없음).
  iPhone은 UI를 다듬은 뒤 출시하며 그때 US$19.99로 올린다. 앱 타깃 기기군은 이미 iPad(2),
  테스트 호스트 `Taption Tests`는 iPhone 측정용으로 "1,2".
- 후보 버전은 `AppVersion.swift`와 `docs/release_notes/`의 노트를 본다. 작성 시점에 00.03.63(369)이
  TestFlight에 업로드되어 Apple 응답이 `build=VALID import=VALID`였다(증거
  `ios/Reports/TestFlight/00.03.63-369.json`). 처리 완료 후 내부 그룹 노출과 iPad 실기 설치는 미확인.
- 대표님 결정: Release 빌드는 sandbox 영수증(TestFlight·심사)이어도 내부 설정 화면을 열지 않는다.
- App Store Connect: 영어·한국어 헤더 1, 검색 결과 1, iPad 13형 스크린샷 3장 업로드됨.
  한국어 설명·키워드는 비어 있음. 유료 앱 계약·세금·은행, 가격(14.99), 빌드 연결, 심사용 메모,
  심사 제출은 대표님 지시가 있어야 한다. 사업자등록은 2026-11-17 완료 예정이었다.

## 이번 채팅의 일: 00.03.64 후속 빌드(대표님 결정 2026-11-16)
범위(`docs/planning_queue/ACTION_ITEMS.md` RB-002, `ios/Reports/REL1116ALL/result.md` "남은 일"·"대표님 결정"):
- 남은 결함 수정: 저장(동기화 패키지 누락 시 격리 대신 보류, 메인 스레드 패키지 I/O, 해독 불가 헤드 대체),
  내보내기(일시정지가 방금 커밋한 청크 덮어씀, 영어 오류 문구 현지화), 일괄 처리(저장마다 전체 재해시,
  파생 사본 GC, 삭제 묘비), 컷 분석(legacy 만료 시 취소 대신 일시정지, `.inactive` CPU 경로, 백그라운드 GPU
  요청), Whisper 기본 모델 체크섬 고정, 진단 업로드 상태 문구 현지화.
- 미룬 파일 분할 2건: `TimelineWaveformGPUScene.swift`, `SharedEditorBottomMenuViews.swift`. 소스 문구 고정
  테스트(각 20~44곳)를 함께 고친다. 분할 뒤 해당 테스트를 모두 돌리고, 가능하면 동작 기반 테스트로 바꾼다.
- 사진에 저장하지 않은 백그라운드 내보내기 결과: 새 내보내기를 시작할 때 저장할지 지울지 묻는다.
- 숨긴 클립 때문에 클립 이동이 거부되면 짧은 상태 문구(영·한, 카탈로그 경유).
- 끝나면: 집중 테스트 + iPad 스택 게이트 통과 시 버전 컷(00.03.64) → 커밋·푸시 →
  `ios/Scripts/build_testflight.sh --authorized`로 TestFlight 업로드(대표님 승인됨). 심사 제출은 하지 않는다.
- 보류: App Store Connect 한국어 문구 입력(초안 `ios/Reports/REL1116ALL/appstore_ko_draft.md`, 부제
  "자막 만들고 편집하기") — 대표님이 Chrome에서 다시 로그인한 뒤 지시하면 입력·저장만.

## 그 다음(우선순위)
1. TestFlight 처리 완료와 내부 그룹 배포를 확인하고, iPad 실기에서 설치·실행·영상 열기를 확인한다.
   iPad USB 데이터 포트 고장 이력이 있으니 연결 상태부터 본다.
2. REL1116ALL의 실기 미검증 항목: 컷 분석 중 백그라운드 전환 후 재개, 숨긴 클립 편집(분할·잇기·트림·
   순서·되돌리기·무음 컷), 세로 영상·가변 프레임 영상 내보내기, 사진 저장 중 일시정지.
3. 감사 스크립트(iPhone 출시 때까지 둠, 대표님 결정): `audit_device_surface_release_scope.py`, `audit_paid_public_release_surface.py`,
   `write_app_store_text_submission_packet.py`, `write_app_store_support_page_artifact.py`가
   아직 "iPad and iPhone"을 기대한다(파이프라인에는 안 쓰임).
4. iPhone UI 점검표 `ios/Reports/CUTGAP1112/iphone_ui_audit.md`의 B·C 항목은 iPhone 출시 전 일감.
5. 30분 4K 컷 분석 실기 측정은 13GB 단일 파일 `devicectl` 전송이 실패해 보류 중. 영상을 4GB 미만으로
   나누거나 기기에서 직접 가져오는 방식이 필요하다.

## 반드시 지킬 것
- Xcode 빌드·테스트는 `ios/Scripts/build_lock.sh`로 직렬화한다. DerivedData·임시파일·시뮬레이터는
  가능하면 외장 HDD 작업 볼륨에 두고 끝나면 지운다. 외장 HDD는 여러 세션이 함께 써서 자주 가득
  차므로, 시작 전에 `df -h`로 Mac과 외장 둘 다 확인한다. 스파스 번들은 지워도 줄지 않으니
  `hdiutil compact`로 돌려준다.
- 스테이징은 패치의 경로만 지정한다(`git add -A` 전체 금지). 다른 세션이 같은 트리를 쓴다.
- 많은 테스트가 큰 파일의 소스 문구를 그대로 확인한다(`sourceText`, `sourceSlice`). 코드를 다른 파일로
  옮기면 그 테스트가 깨지니, 옮긴 뒤 해당 테스트를 돌리고 경로를 맞춘다.
- 공용 기기: `/tmp/device-queue.md`를 읽고 줄을 추가한다. 기존 앱 위에 설치만 하고 앱 삭제·재부팅·
  `--remove-existing-content true`는 하지 않는다. 대표님 개인 화면이 찍힌 캡처는 바로 지운다.
- TestFlight: "테스트플라이트 연결해서 빌드업해" = `ios/Scripts/build_testflight.sh --authorized`.
  `altool` 단계는 종료 코드로 판정하지 않는다(401에도 0). Issuer ID는 바이트 그대로 쓴다.
  업로드·App Store Connect 변경은 명시적 지시가 있어야 한다.
- Release 스택 게이트(`ios/Scripts/check_release_stack.sh`, `build_testflight.sh`가 실행)는 이제 iPad
  시뮬레이터에서 896KB로 돈다. iPad 첫 화면은 iPhone보다 깊어서, 새 `ObservableObject`에 `@Published`를
  추가하면 그 클래스의 `publishedKeyPathsForPrewarm()`과 `PublishedKeyPathPrewarm` 목록에도 넣는다.
  다른 세션 시뮬레이터를 건드리지 않도록 `TAPTION_STACK_GATE_SIMULATOR`로 자기 iPad 시뮬레이터를 지정한다.
- 봉인된 `TaptionCutAnalysisKit`과 `SourcePackages`·`Package.resolved`를 우회 목적으로 고치지 않는다.
- 소스/빌드, 설치, 이름 있는 테스트, 실기 관찰, App Store 상태는 각각 별개의 근거다.
