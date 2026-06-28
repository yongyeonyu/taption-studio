DEX_REVIEW_READY
역할: 한결 (architecture / rollback / state ownership)
범위: Whisper C09 post-v1 correction contract
읽은 파일:
- [docs/speech_stt/Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [ios/Taption/Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift)

결론:
Whisper STT 이후의 자막 교정(Post-v1 correction) 레이어를 설계함에 있어, **외부 거대 언어 모델(LLM) API 연동에 수반되는 데이터 프라이버시(Privacy Disclosure) 리스크**와 **임포트/익스포트 과정에서 발생하는 자막 데이터 파괴 위험(False-Confidence Risk)**을 엄격하게 차단하기 위한 아키텍처 가이드를 수립했습니다.

특히 런타임에 외부 데이터가 유출되는 API 호출 방식보다 사용자 주도의 수동 파일 라운드트립(Manual SRT AI Round Trip)을 1순위 안전 장치로 정의하고, 데이터 오염 방지를 위한 Autosave 및 One-Step Rollback 검증 계획을 구체화했습니다.

findings:
1. **제3자 API 연동 및 프라이버시 고지 위반 위험 (False-Confidence)**
   - OpenAI/Gemini/Claude 등의 HTTPS API를 직접 연동하는 방식은 사용자의 자막 텍스트 데이터가 외부 서버로 전송되어 처리됩니다.
   - iOS App Store 심사 지침(Guideline 5.1.1 - Data Collection and Privacy)에 따르면, 사용자 데이터를 외부 AI 제공업체에 전송할 경우 반드시 명시적인 **개인정보 취급 방침 동의(Opt-in) 팝업**과 **BYOK(사용자 API Key 제공) 가이드라인**이 필요합니다.
   - 이를 명확히 분리 고지하지 않으면 Apple 앱 검수 시 즉각적인 Reject 사유가 되며, 데이터가 디바이스 외부에 유출되지 않는다는 v1의 'On-device Privacy' 마케팅 일관성이 훼손됩니다.
   - **대비 설계**: v1 단계에서는 외부 API 호출을 봉인하고, 온디바이스 상태를 100% 보장하는 **Manual SRT AI Round Trip**을 Source of Truth로 유지합니다.

2. **Manual Round Trip 시 외부 데이터 오염 및 Overwrite 리스크 (Rollback/Autosave)**
   - 사용자가 자막을 ChatGPT Pro 등의 웹/앱에 복사하여 교정을 거친 뒤 다시 Taption으로 임포트할 때, 외부 LLM이 임의로 자막의 타임코드를 흔들거나, 중간 세그먼트를 임의로 삭제/병합하여 SRT를 반환하는 오염 리스크가 큽니다.
   - 이 오염된 자막이 유효성 검사 없이 기존 트랙에 Overwrite될 경우, 사용자가 심혈을 기울여 편집해둔 `user_edited` 행들 및 오리지널 타임코드가 영구 유실(Data Loss)되는 치명적인 상태 붕괴가 초래됩니다.
   - **가드 장치**:
     - **세그먼트 고유 식별자(UUID) 검사**: AI Review Bundle 내의 `manifest.json`에 프로젝트 해시 및 각 세그먼트 ID(UUID)를 명시적으로 주입하여 반출합니다. 재진입(Import) 시 UUID와 타임코드 연속성 검증을 거쳐 불일치할 시 임포트를 거부(Reject)합니다.
     - **강제 사전 자동저장(Autosave before Import)**: 외부 파일 임포트 액션이 트리거되는 즉시 현재 트랙 상태에 대해 강제 스냅샷 백업(e.g. `autosave_before_ai.json`)을 생성해 디스크에 저장합니다.
     - **Diff Preview 및 One-Step Rollback**: 교정된 항목의 텍스트 변동점(Diff)을 유저에게 visual preview로 노출하여 승인을 거치게 하며, 적용 후에도 즉시 백업본으로 복구할 수 있는 물리 롤백 액션을 바인딩합니다.

3. **Apple On-device Intelligence (Writing Tools) 적용의 한계**
   - iOS 18+ Apple Intelligence의 Writing Tools 등은 시스템 standard 텍스트 콤포넌트(UITextView 등) 위에서만 시스템 단으로 활성화됩니다.
   - Taption의 커스텀 메탈/SwiftUI NLE 타임라인 트랙 전체를 한 번에 Apple Intelligence API에 넘겨 정제하는 native API는 제공되지 않으므로, 이 시스템 기능을 타임라인 전반의 일괄 STT 교정 엔진으로 활용할 수 있다고 설계상 과신(False-Confidence)해서는 안 됩니다.
   - **대비 설계**: 오직 개별 자막 편집용 [SubtitleTextSliceControlView](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Editor/SubtitleTextSliceControlView.swift) 내의 텍스트 박스 입력 영역에서만 Apple Intelligence Writing Tools가 자연스럽게 동작하도록 뷰 포커스 및 텍스트 델리게이트를 온전하게 보존하는 방향으로 설계합니다.

defer:
- Gemma 또는 온디바이스 Llama 기반의 모바일 로컬 LLM 추론 엔진 직접 탑재는, WhisperKit 모델 적재만으로도 Jetsam 메모리 한계(300~500MB peak)에 도달하는 기기 성능 리소스를 고려해 post-v1 이후의 고사양 하드웨어(e.g., M시리즈 iPad 이상) 타겟 모듈로 연동 연구를 무기한 보류(defer)합니다.

덱스 확인 포인트:
- **유효성 거절 조건**: 외부 자막 임포트 시, 텍스트 편집 외에 세그먼트의 시간 범위(Timecode Window)나 총 개수(Subtitle Count)가 어긋날 때 자동으로 병합(Merge)을 시도할 것인지, 혹은 일관성 불일치로 엄격히 Reject 처리할 것인지 정책 수립 필요.
- **Rollback UX 스펙**: AI 적용 전 백업 데이터 복원 버튼을 설정 메뉴 내부 "AI 복원" 항목으로 둘지, 혹은 타임라인 상단에 임시로 노출할지 UI 가이드라인 조율 필요.
