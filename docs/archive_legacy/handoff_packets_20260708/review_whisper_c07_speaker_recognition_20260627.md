DEX_REVIEW_READY
역할: 유진 (Editor Workflow / Interaction Clarity)
범위: Whisper C07 speaker recognition UI mapping QA slice
읽은 파일:
- [docs/speech_stt/Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
결론: Local Speaker ID를 기존 UI 컴포넌트(아이콘, 아바타 이모지, 접두사 대시, 화자 색상)와 매핑할 때 발생할 수 있는 편집 작업 오버라이트 유실, 가시성 파편화, 비정상 화자 바인딩으로 인한 작업 흐름 회귀(Workflow regression) 및 거짓 확신(False Confidence) 위험을 분석하고, 3분 시뮬레이션 테스트 검증 요건을 확립했습니다.

findings:
1. Interaction & Workflow Risks
  - **Speaker Override Customization Collision**: Progressive recognition 도중 사용자가 앞부분 자막의 화자 정보(이름, 아바타)를 직접 편집했을 때, 화자 정보 변경(`previous.speaker != current.speaker`)이 보호 조건에 들어가지 않으면 지연 도착한 다음 윈도우 스냅샷에 의해 수정한 화자명이 기계 전사본(예: "Speaker 1")으로 덮어써져 작업 내용이 유실됨.
  - **Color Coding Visibility & Contrast Jitter**: 화자별로 고유 색상 및 테두리를 매핑하여 타임라인에 표시할 때, 에디터의 다크/라이트 모드 배경에서 자막 글자 혹은 타임라인 텍스트 가시성(Contrast ratio)을 깨뜨릴 수 있음.
  - **Unassigned Speaker Blank Slate UX**: 화자 분석 모델이 특정 구간의 화자 감지에 실패하여 `speaker == nil`인 자막 세그먼트를 렌더링할 때, UI에 빈 공간이나 깨진 기본 이모지가 그대로 노출되는 렌더링 예외 발생 우려.

2. False-Confidence Risks
  - **Dummy Speaker Field Unit Test Pass**: 유닛 테스트에서 단순히 `segment.speaker`에 값이 할당되었는지만 검증하여 합격(False Confidence) 처리를 하지만, 실제 UI 상에서는 화자 아바타 영역 클릭에 반응하지 않거나 키보드 팝업에 편집 윈도우가 가려져 힛테스트가 차단되는 실작동 결함을 잡아낼 수 없음.
  - **Late-binding Identity Splitting**: 윈도우 단위로 progressive 병합이 될 때, 앞쪽의 "Speaker 1"과 뒤쪽의 "Speaker 1"이 같은 인물임에도 내부 dynamic matching 링킹 오류로 별도의 화자 아바타 데이터가 할당되는 late-binding 결함이 단순 텍스트 검사에서는 묵인됨.

3. Same 3-minute HeyDealer Clip에서의 테스트/로그 검토 요건
  - **Speaker Protected Segment Persistence**: 3분 비디오 전사 중 특정 자막의 화자 정보(`speaker`)를 "User Speaker"로 편집 후 `protectWhisperProgressiveSegment` 처리가 완료되었을 때, 후속 recognition 윈도우가 완성되어 병합되어도 변경한 화자명이 그대로 유지되는지 검증.
  - **Speaker Undefined Fallback Layout**: 화자 정보가 `nil`인 세그먼트를 렌더러에 주입하고, 화면상에 깨짐 없이 기본 회색 기본(Fallback) 템플릿과 대시 아웃라인으로 정렬되는지 snapshot 검증.

defer:
- 듀얼 화자 감지 시 아바타 컬러맵의 가시성 색상 대비율(Contrast ratio) 자동 보정 연산 및 화자 이름 변경 팝업의 텍스트 필드 포커스 제스처 테스트는 실제 앙상블 Diarization 매핑 구현 단계로 이관하여 보류합니다.

덱스 확인 포인트:
- 화자 정보 수정 제스처 발생 시 `AutomationLogger`에 남아야 할 핵심 로그 필드:
  - `segment_id`, `before_speaker`, `after_speaker`, `edit_trigger` (`"user_override"` 검증), `timeline_row_index`, `speaker_color_hex`
