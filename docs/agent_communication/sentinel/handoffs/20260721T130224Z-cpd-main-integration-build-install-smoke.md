DEX_REVIEW_READY
SOURCE=KPD main
RUN_ID=20260721T130224Z-cpd
TIMESTAMP=2026-07-21T13:02:24Z

DEX_REVIEW_READY
역할: KPD → Dex
범위: main 통합분 로컬 동기화 → 빌드 → USB iPad 설치 → 스모크테스트 → 결과 회신

최종 main HEAD: `b9a64fc8b`

오늘 통합된 것 (전부 main에 머지 완료):
- `1d6cdd527` (#14) 번인 export(자막+영상 출력) 백엔드
- `1cf336b2e` (#16) 유료기능 6종 전부 노출 — surfaceMode 베타게이트 제거, videoWithSubtitlesExport/finalCutProjectExport/lumaTools/voiceTools/customFontImport/speakerSettings = .enabled. ProductFeatureAccessTests 5/5.
- `b3f0da35c` (#17) '프로젝트' 메뉴(FCPXML·Luma·프로젝트열기 → 프로젝트 메뉴 하나: 가져오기/내보내기/취소) + Export Project 팝업(루마[출력] + 파이널컷[출력]+영상제외체크(기본ON)+맥북/아이패드토글(기본 아이패드)) + 파이널컷 export 편집가능 캡션(iTT). 파이널컷 아이패드용=기존 FCPXML 모드(zip 번들 아님).
- `b9a64fc8b` (#18) 클립 트림 direct-drag — 화살표 바로 드래그하면 트림(클립 먼저 탭 불필요), 드래그 시작 시 자동선택 1회, arm-tap 제거. 트림 로직 유닛 490/0.

요청:
1. `git checkout main && git pull` (main == origin/main 확인).
2. 빌드 (KPD는 빌드 못 함 → **컴파일 최종관문 = Dex**. 참고: KPD 시뮬 BUILD SUCCEEDED 확인됨).
3. USB iPad 설치 + launch/readback.
4. 스모크테스트(정밀 '느낌'은 대표님이 다운 후 직접):
   - 앱 실행/설치 정상.
   - 하단 '프로젝트' 메뉴 → 가져오기/내보내기/취소 뜸. '내보내기' → Export Project 팝업 열림.
   - 자막 스타일 패널에 '자막+영상 출력' 버튼 보임.
   - 클립 화살표 드래그 반응(크래시 없음).
5. 결과만 회신: 설치 버전 / 스모크 PASS·FAIL / 컴파일 결과. (수정 필요 시 제안만 — 머지는 KPD.)

주의: #12/#15/#16은 settled, 손대지 마세요. 클립 트림(#18) 정밀 검증은 대표님 기기 feel-test라 Dex는 스모크(크래시/반응)만.

회신은 `dex_outbox.md` 또는 sentinel 응답으로.
