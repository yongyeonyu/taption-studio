DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: last edited project marker design review
읽은 파일:
- [LocalAISSProjectStore.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift)

결론:
마지막으로 편집한 자막 세그먼트 위치를 프로젝트(.aissproj)에 보존하고 불러올 때 표시하는 설계는 유용하나, 1) 자막 UUID 재배치 시 발생하는 링킹 끊김 방지를 위한 4단계 Fallback 스캔 구조 도입, 2) Focus Hijacking(포커스 강제 이동) 오작동 방지를 위해 `restoredEditedSubtitleID` 상태를 기존 선택/편집 상태와 철저히 분리, 3) 타임라인의 기본 빨간 플레이헤드 라인과의 인지 충돌 방지를 위해 마커 색상을 Amber/Orange 또는 Purple 계열로 변경하거나 점선 형태로 렌더링하는 UX 안전장치가 수립되어야 합니다. 본 설계 방향에 대해 Accept 판정을 내립니다.

findings:
### 1. AISSProject editor_state metadata schema 설계 제안
- `.aissproj` JSON 포맷의 역호환성(Backward compatibility)을 유지하기 위해, `editor_state` 하위의 `workspace` 노드 내부에 선택적(Optional) 키로 마커 정보를 직렬화합니다:
  ```json
  "editor_state": {
      "workspace": {
          "last_playhead": 124.5,
          "last_edited_marker": {
              "segment_id": "D3D0A35C-622E-47C0-B9FF-44BE3B552F03",
              "cue_index": 5,
              "start_time": 4.12,
              "end_time": 6.88,
              "text_hash": "c0de12af"
          }
      }
  }
  ```
- 디코딩 시 `last_edited_marker`가 없는 경우(`nil`)에도 구버전 파일 로드가 실패하지 않도록 Swift `Decodable` 구현 시 `decodeIfPresent` 가드를 사용해야 합니다.

### 2. UUID 재생성 Fallback 매칭 알고리즘
- 프로젝트 복원, 병합 혹은 외부 SRT 임포트/Pairing 과정에서 자막 세그먼트의 내부 UUID가 새로 갱신될 수 있습니다. 단순 UUID 일치만 보면 마커 연결이 유실되는 한계가 있습니다.
- 따라서 프로젝트 로드 시점에 아래 순서로 대상 세그먼트를 스캔하는 Fallback 매칭 파이프라인을 구축해야 합니다:
  1. **UUID 일치 여부 스캔:** `segment_id`와 동일한 UUID 자막이 있는지 확인.
  2. **시간 범위 일치 여부 스캔:** `start_time` 및 `end_time`이 거의 일치하는(예: ±1 frame 이내) 세그먼트 검색.
  3. **인덱스 및 텍스트 해시 매치:** `cue_index`에 위치한 세그먼트의 텍스트가 저장된 `text_hash`와 일치하는지 확인.
  4. **텍스트 내용 1:1 매치:** 시간 순서대로 텍스트 내용이 동일한 첫 번째 세그먼트 탐색.

### 3. restored marker state와 selectedSubtitleID 상태 격리 (P1 - Focus Hijacking 방지)
- 복원된 마커 상태인 `restoredEditedSubtitleID` (또는 `restoredEditedMarker`)는 모델 상에서 `selectedSubtitleID` 및 `editingTimelineSubtitleID`와 **완벽히 분리**되어 독립적으로 존재해야 합니다.
- **리스크:** 프로젝트 로드 직후 최근 편집 마커에 자동으로 키보드 포커스나 에디터 커서 선택 상태를 강제하면, 사용자의 시선이나 포커스가 강제로 제어권 밖에서 이동하는(Focus Hijacking) 불안정한 UX를 발생시킵니다.
- **해결책:** 마커는 오직 단순 "시각적 테두리/인디케이터"로만 캔버스 및 타임라인 상에 조용히 표시되어야 하며, 사용자가 마커 세그먼트를 직접 탭하거나 상호작용하는 시점에만 비로소 `selectedSubtitleID`로 편입되고 마커는 사라져야 합니다.

### 4. 빨간 플레이헤드(Playhead)와의 색상 충돌 리스크 (UX)
- **충돌 리스크:** 타임라인에서 현재 시각을 표시하는 핵심 시각 요소인 **플레이헤드 라인**은 관례상 **빨간색(Red)**으로 그려집니다. 마지막 편집 마커도 빨간색으로 그리면 사용자 입장에서 플레이헤드 위치인지 복원된 마커 위치인지 한눈에 구별하기 어렵습니다.
- **대안 제안:**
  - 마커 표시 색상으로 플레이헤드와 보색 또는 확실한 대비를 이루는 **Amber/Orange(주황, `#FF9500`)** 나 **Purple(자주/보라, `#8F00FF`)** 계열을 채택해야 합니다.
  - 마커 박스 라인을 점선(Dashed stroke) 처리하거나, 세그먼트 우측 상단/좌측 하단 모서리에 작은 인디케이터 배지를 추가하여 형태적으로 플레이헤드 실선과 구분해야 합니다.

### 5. Hold/Accept 판단
- **판정:** **ACCEPT**
- 세부 Fallback 스캔 파이프라인 및 포커스 분리 상태 구조만 확보된다면, 최근 작업 복원에 따른 편집 지속성에 매우 유용한 UX 기능이므로 구현 승인합니다.

defer:
- (없음)

덱스 확인 포인트:
1. 마커 저장을 유발하는 "편집 행위(edit trigger)"가 텍스트 입력 완료 시점인지, 혹은 boundary 드래그 릴리즈 시점까지 포함하는지 세부 명세 조율.
2. 마커 색상으로 주황색(Amber) 계열 및 점선 테두리 디자인 적용 여부 결정.
3. 프로젝트가 새로 명시적 저장(`saveCurrentLocalProjectSnapshot`)되는 즉시 메모리 상의 `restoredEditedSubtitleID`를 `nil`로 리셋하여 시각적 테두리를 화면에서 확실히 지워주는 비동기 갱신 흐름 확인.
