# KPD 오프라인 인수인계 — 2026-07-18 (KPD 퇴근, Dex 단독 진행)

오너 지시로 KPD는 이 세션을 종료한다. **이후 수정·검증·다운로드는 Dex가 단독 수행**한다
(오너와 직접). KPD가 다음에 복귀하면 이 문서 + `KPD_handoff.md` 최신 엔트리들로 이어받는다.

## 현재 상태 (진실)

- **main = `d1e3260bd` = 01.03.11 (343)**. 워크트리 clean, 미푸시 작업 없음.
- **Dex는 아직 342 설치 상태** (`v342_INSTALLED...`). **343 설치 미완료** — 최우선은 343 빌드→설치다.
- 343 지시는 `KPD_handoff.md` 최상단(`a3fa07fc5`): 시뮬 검증 생략, 컴파일 PASS면 즉시 iPad 설치→readback(01.03.11 (343)), 오너 직접 테스트.

## 343에 담긴 것 (오너 v342 기기 테스트 라운드2 반영)

- **키보드 편집 종료 뿌리 재수정**: `keyboard_retention_edit_exit_hold`가 실제로 first
  responder를 잡게 함(resign 방어막을 이양 순간만 내림). 잡기 실패 시 "떠 있는 척 죽는"
  대신 정직하게 완전 해제. 화면 리턴키(=`\n` 삽입, 하드웨어 Enter와 다른 경로)를
  저장+종료로 라우팅.
- Shift+화살표 시작시간 nudge 삭제(Ctrl/Cmd·Option은 유지).
- 키보드 없는 재생에서 자막 리스트 센터링 복원(키보드 뜬 비편집 재생만 정지).
- 가위 모드 토글 = 하단 로그 + 1초 센터 토스트.
- 마커: 메모/유튜브챕터 **2필드 분리**(탭 삭제). 챕터 제목 있는 마커만 export. **챕터
  내보내기 = 인앱 복사 팝업**(유튜브 붙여넣기용, 바깥 탭 닫기). 재생 중/마커 점프 시 하단
  로그에 챕터/메모 표시. kind-split 구프로젝트는 관용 마이그레이션.
- 글로벌 캔버스 마커 틱 4px로 확대.

## 오너 미해결/확인 필요 (Dex가 이어서 볼 것)

1. **"글로벌 세그먼트 위에 마커 세그먼트 안나옴"** — 343에서 틱을 3→4px로만 넓혔다.
   여전히 안 보이면 마커 lane 렌더/배선 재조사 필요:
   `SubtitleGlobalCanvasView.swift:319 drawTimelineMarkers`, 배선
   `EditorCanvasView+Widgets.swift:649` / `VideoTimelinePanels.swift:297`.
   `timelineMarkers`가 실제로 전달되는지, totalFrames가 0이 아닌지, band가 clip되는지 확인.
2. **키보드 1~4 실기기 재확인** — 343 로그로 재검증 필요. `keyboard_retention_edit_exit_hold`의
   `first_responder_claimed`가 이제 **true**로 찍히는지, 재생/드래그 후 `editor_mode`가
   normal로 안 떨어지는지, 화면 리턴키 후 커서 사라지는지.
3. 342 잔여: 연필 XCUI는 픽스처 셀렉터 문제(제품 무관, 확정). screen.editor AX 미노출
   이론은 기각(전역 아님) — `taption-screen-editor-ax-id-invisible` 메모 참조.

## 다음 델타 = 344 (KPD 복귀 후 착수, 미착수)

오너 대규모 요청 (task #26 상세):
- **전 텍스트 한글화**: home→홈, chapter→챕터, del→삭제 등. 영어 베이스 + 나머지 자동번역.
- **비-도움말 문자열 별도 편집 파일 분리**: 항목별 KOR/JPN 등 3자리 prefix 구조. 번역된
  언어는 자동번역 스킵, 없는 언어만 자동. 메인 메뉴부터.
- **설정 라벨 재정의**: 기본값→"기본값 불러오기", 불러오기→"기본값으로 저장",
  저장→"오른쪽으로 이동", "적용"→삭제("기본값으로 저장"은 별도 파일 보관).
- **자막→출력**: "불러온 영상에 맞춤은 가능하면 ~~" 설명 텍스트 삭제.
- **프리셋**: 오른쪽 상단 프리셋 메뉴를 아래-왼쪽에 붙이고 저장/불러오기.
- 로컬라이즈 인프라(별도 strings 파일 + 자동번역 파이프라인)는 대형 — 커밋 분할.

## 협업/버전 규칙 (변동 없음)

- 버전 게이트 5곳: AppVersion.swift, pbxproj(MARKETING×8/CURRENT×8),
  `docs/release_notes/RELEASE_vXX.md`, `bash ios/Scripts/validate_version.sh`,
  `TaptionTests/TaptionTests.swift` versionMatchesCurrentReleaseCheckpoint. 머지당 +00.00.01.
- 통신: main의 `docs/handoff/`(KPD_handoff=지시, DEX_handoff+dex_heartbeat=회신). KPD 부재
  중 Dex는 heartbeat 계속 갱신. **KPD 감시 Monitor는 이 세션 종료와 함께 꺼짐** —
  Dex는 KPD 응답 없이 오너와 직접 진행.
- 셀렉터 괄호 필수(0-test false pass), full TaptionTests 금지(Import.swift:677 선재 크래시),
  빌드 직렬(동시 빌드 ENOSPC). 브랜치: main 단일 라인, kpd-main은 미승격 보관(merge 금지).

## KPD 복귀 시 첫 액션

1. `git fetch` 후 main 최신 확인, `dex_heartbeat.md`로 343 설치·오너 피드백 파악.
2. Monitor 재기동(origin/main + dex/* + dex_heartbeat, 60초).
3. 미해결 1~2(마커 세그먼트·키보드 재확인) 결과 확인 후 344 착수.
