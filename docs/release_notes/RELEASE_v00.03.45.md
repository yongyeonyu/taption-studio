# Taption 00.03.45 (350)

- Release app version: `00.03.45`
- Document version: `00.03.45-ios`
- App build number: `350`
- Request: 대표님 지시(2026-10-21) "워크트리 클린 메인 커밋 푸쉬하고 테스트플라이트 빌드업". 349 위에 아이폰 세로 편집기 재구성(IPHN019A1 2–4단계)과 그 코드 리뷰 수정(RVW020M1), BUG-006 배치 워커 해제 수정을 더한 TestFlight 후보. 349는 이미 업로드됐으므로 350을 쓴다.
- Candidate source: 커밋된 `main` HEAD(버전 컷 커밋). 이후 소스 변경은 다음 컷에서만 새 라벨을 얻는다.

## Changes

- 349 대비(아이폰 세로, iPad·가로 불변, IPHN019A1): 더보기·스타일·자동 자막이 아이폰 바텀 시트로 열림, 접을 수 있는 6/9버튼 재생 알약(36 pt, 키 열 항상 표시, 터치 위젯 선 위에 고정), 자막 3줄 보장과 한 줄 단위 미리보기 높이 핸들, 상태 표시줄 영역까지 쓰는 가운데 정렬 미리보기와 그 위에 뜨는 상단 레일, 작은 시간 태그, 홈 인디케이터 위로 올린 저장·내보내기·실행취소·재실행 탭 아이콘, 터치 위젯 모서리의 22 pt 줌 스트립, 스플래시 로고를 워드마크 높이로 축소, 도움말 헤더 축소.
- 349 대비(리뷰 수정, RVW020M1): 키보드 편집 상단 안전 영역, 가로 모드 오버레이 게이트, 핸들 클램프·히트 영역·취소 시 복원; Save As가 새 작업 세트를 스테이징 복사 후 교체로 시드; 사용자 데이터 경로의 force unwrap 2곳을 guard로 교체.
- 349 대비(BUG-006): 배치 워커 어댑터가 해제되면 진행 중 run을 중단.
- 349 대비(테스트 전용): 타이밍 민감 테스트 13개에 `.timingSensitive` 태그와 직렬 레인(BUG-005), 9버튼 분기의 `footerBoundaryJumpButtonsRetainNormalActionOnly` 수정.
- 대표님 결정: 44 pt 미만 터치 타깃 유지(줌/토글 22, 빠른 아이콘 28), Release 환경 프로브와 페이서 리셋 유지.

### 349까지의 변경(유지)

- 파형 Metal drawable nil 시 세대당 한 번 재그리기, 적응형 예산 변경 시 재준비, 앱 비활성 시 경계 드래그·선택 이동 취소, burned 익스포트 실패·취소 시 임시 폴더 삭제, 하단 메뉴 상태 타이머 수정; `ExportThermalPacer`·`SubtitleExportFileNaming` 통합.
- 공개 이름 FINALiER, 아이콘 전용 하단 메뉴, 글꼴 위계·WCAG 대비 통일(UXD015H), 접근성 라벨(CMP-023).
- `.finalier` 원자 프로젝트 패키지 단일 정본(PKG015F504): iCloud 미다운로드 보호, 세대 스냅샷, 재연결/통합. 구형 `.aissproj`/네이티브 FCPXML 프로젝트는 열리지 않는다(대표님 결정).
- 자막 작업 대기열: 메모리/발열 일시정지 자동 재개, 완료 항목 편집·생성 중 항목 잠금, 한 실행당 Files 폴더 한 번 선택(QUE018/SUB018); 발열 사다리(THM018).
- 찾기/바꾸기·텍스트 정리·대본/QC 내보내기·WebVTT 가져오기·용어집(CMP015C), 전환 효과 13종(TRN015D), 컷 검출 6단계(CUT015E), 한국어 맞춤법 사전, 자동 언어 감지 95% 미만 시 기기 언어 유지(LANG019), 대기열 항목 편집기 열기 시 자동 메뉴 활성(QSET019), 작은 컨트롤 터치 영역 확대(A11YT019).
- 도움말 90단계 가이드는 출시 게이트로 공개 빌드에서 숨김(26/90 캡처, HLP015G503 후속).

## Evidence status

- 소스/단위: 아이폰 세로 단계별 빌드와 포커스 테스트는 시뮬레이터(iPhone 17, iPad Pro 13)에서 통과. 2026-10-21 전체 회귀는 아이폰 시뮬레이터·`/private/tmp` 클론에서 돌아 기준선으로 쓸 수 없고(`ios/Reports/PKG015F504/b2b/result.md`), 회귀 1건(`footerBoundaryJumpButtonsRetainNormalActionOnly`)은 `c0ebe56e0`에서 수정됐다. 같은 리비전의 iPad Pro 13 전체 회귀는 아직 없다.
- 실기기(2026-10-21): 350 소스와 동일한 `955600e64`(문서 커밋만 추가)를 iPad Pro 12.9에 개발 서명 Debug로 설치, readback `00.03.45 (350)`(`ios/Reports/FEA350I01/result.md`). 이후 같은 iPad와 iPhone 18 Pro Max에는 컷 이후 소스 `16448a7c4`가 덮어써져 350이 아니다. 아이폰 세로 레이아웃은 어떤 실기기에서도 터치로 관찰되지 않았다.
- 회귀 기준선(2026-10-21): iPad Pro 13 시뮬레이터·저장소 경로 전체 회귀는 `16448a7c4`에서 실행(BUG-005). 350 리비전 자체의 전체 회귀는 없다.
- 아카이브·내보내기·업로드(2026-10-21): 스냅샷 `09c7ac21e`(추적 변경 0)에서 격리 DerivedData로 아카이브 exit 0, IPA readback 00.03.45 (350) / 프로비넌스 `09c7ac21e`(-dirty 없음), altool 업로드 exit 0(VERSION 350, PROCESSINGSTATE VALID, INTERNAL_ONLY). 1차 시도는 다른 세션의 DerivedData 비우기로 실패. 상세는 `ios/Reports/REL018/result.md` 350 절. App Store Connect 처리 완료·Internal 그룹 노출은 미확인, 실기기 설치·readback 없음.

## Candidate-specific unproved gates

- 350 실기기 관찰(아이폰 11 Pro): 접힌/펼친 재생 알약, 미리보기 높이 핸들, 미리보기 위 상단 레일, 빠른 아이콘, 키보드 편집, 가로 전환, 상태 표시줄 영역 사용(다이나믹 아일랜드 기기는 별도).
- 349에서 이월: 자동 언어 감지(새 분석 영상), 발열 `.critical`, 메모리 경고 자동 재개, VoiceOver·Switch Control, 하드웨어 키보드·Pencil, iCloud 플레이스홀더, XCUITest 스모크. 파형 drawable 재시도·예산 변경 재준비·경계 드래그 중 앱 전환 취소는 `ACTION_ITEMS` PV-006.
- 350 리비전의 전체 회귀(기준선은 `16448a7c4`에서 갱신 중, BUG-005).
- 도움말 가이드 캡처 64단계 미완(공개 빌드 숨김).
