# RELEASE v01.03.01

Release app version: `01.03.01`
Document version: `01.03.01-ios`
App build number: `333`

Status: `OWNER_UX_BATCH_CANDIDATE` / `NOT_UPLOADED`

## Source scope

- Base: v332 merged `main` (`ca4cd7b66` 시점의 `d31ba4b8d` 머지 포함).
- 오너 지시 6건 일괄 수정. 팜리젝션(구 333)은 오너 확정으로 334로 이월.

## 변경 — 오너 지시 6건

### 1. 프로젝트 rename 미반영 (근본 수정)
`.fcpxml`은 XML인데 `renameProject`가 JSON으로 파싱하다 **파일 이동 전에 throw** →
상위 catch가 삼켜 "타이핑은 되는데 이름이 안 바뀜"으로 관측. 카드 이름은 파일명 stem에서
읽으므로 파일이 안 움직이면 이름도 안 바뀐다. delete는 파싱이 없어서 됐다.
수정: 파싱 제거(XML은 미디어를 파일명으로만 참조 — 무변경 이동), stem 유도물 동행 리네임
(`<이름>.assets`, `<이름>.srt`, `manifest.json`의 `project_filename`+`relative_path`
— 실스키마 `taption.fcpxml_project_assets.v1` Codable), 이동 실패 시 롤백.
`duplicateProject` 동일 재작업. **테스트 픽스처가 `.fcpxml`에 JSON을 써서 버그를 은폐** —
실제 writer 형식으로 전면 교체.

### 2. 프로젝트 로드 직후 글로벌 캔버스 박스 요동
두 겹: (a) 뷰포트 디바운스가 200ms 묵은 오프셋을 재발행(줌 쪽 `scheduleZoomScalePropagation`에
이미 문서화된 동일 버그의 미수정 쌍둥이) → 발사 시점 값 발행 + 복원 시 펜딩 취소.
(b) 저장 오프셋 복원 vs 자동 재센터 2곳(onAppear/sourceName)의 경쟁 →
`TimelineViewportState.holdsRestoredOffset` 게이트, sourceName 도착 시 소비(로드 윈도우 한정).
덱스의 v331 수정(committed-scrub 정리)은 스크럽 후 경로라 이 버그와 직교 — 그대로 유지.
스토어 회귀 테스트 3개 추가.

### 3·4. 비디오 플레이어 위젯 — 왼쪽 잘림 + ㄴ핸들/더블탭 비율
`baselineAlignedVideoRect`가 고정 16:9 폭을 클램프 없이 우측 정렬(x 음수 가능) →
기본(비16:9) 프레임에서 왼쪽이 잘림. 수정: 폭을 위젯 폭으로 클램프(x≥0) —
비디오는 guideRect로 aspect-fit되므로 **기본값·핸들 드래그 중·더블탭 리셋 후 언제나
플레이어 프레임 안** (오너 불변식).

### 5. 기본 레이아웃 — 파형 트랙 중앙선 = 캔버스 세로 50%
pad-landscape 기본 `topHeightFraction`을 파형 밴드 구조([눈금자 47pt][트랙]) 보정 포함
계산식으로 교체: `topHeight + waveformHeight/2 + 23.5 = H/2`. 분할 비율은 어디에도
persist되지 않으므로 전 사용자 즉시 적용. 핀 테스트 2개를 의미 불변식으로 교체.

### 6. 타임스탬프 테두리 박스 제거
플레이헤드 시간/프레임 위젯(`PlayheadTimeFrameWidget`)의 흰색 스트로크 오버레이 삭제.

## 검증
- KPD 정적: 전 파일 `swiftc -parse` PASS · 소스핀 앵커 잔존 확인 · validate_version.sh PASS(01.03.01)
- **build-unverified** — 빌드/기기 검증은 Dex

## Dex 검증 게이트 (가벼운 것 → 무거운 것)
1. 컴파일 + focused: `LocalAISSProjectStoreRenameDuplicateTests`(전면 재작성),
   `TimelineInteractionStateStoreTests`(신규 3), `EditorWidgetLayoutTests`(불변식 2)
2. 기기: 홈에서 프로젝트 카드 rename → **이름이 즉시 바뀌고**, 그 프로젝트가 **정상으로 열리는지**
   (자막·마커·VAD 포함), duplicate도 확인
3. 기기: 프로젝트 열기 직후 글로벌 캔버스 박스가 **요동 없이** 저장 위치에 안착하는지
   (여러 번 열고 닫기 반복)
4. 기기: 비디오 플레이어 기본 상태에서 **왼쪽 안 잘리는지**, ㄴ핸들 드래그 전 구간 + 더블탭
   리셋에서 비디오가 프레임 밖으로 안 나가는지
5. 기기: 기본 레이아웃에서 파형 트랙 중앙선이 화면 세로 중앙에 오는지 (눈대중 OK)
6. 기기: 타임스탬프 위젯 테두리 박스 사라졌는지
