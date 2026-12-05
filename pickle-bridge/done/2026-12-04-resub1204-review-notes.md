# RESUB1204 — FINALiER 심사 재제출: 빌드 385 확인 2건

대표님 지시 (2026-12-04): 심사 노트 초안을 브릿지에 추가.

## 배경

- FINALiER 00.03.78 (빌드 385)이 2026-12-03 Guideline 2.1 Performance: App Completeness — 'Information Needed'로 반려됨. 기능 결함이 아니라 심사 노트·화면 녹화 미첨부가 사유.
- App Review Information Notes 영문 초안은 비야가 작성 완료 (아래 전문). 재제출 전에 빌드 385 기준으로 확인할 2건이 남아 있다.

## 확인할 것 (맥에서 코드·빌드 확인)

1. 펜 편집 모드(파형 긁기·타임라인 컷·손글씨 자막 수정)가 빌드 385에 포함돼 있는가.
2. 앱에 샘플 클립이 번들돼 있는가. 번들돼 있으면 파일명·포함 위치도 함께.

## 회신 방법

- 두 항목의 확인 결과를 브릿지 회신 파일로 남길 것. 포함 여부에 따라 비야가 노트 문구를 확정한다 (샘플 클립이 없으면 'Photos 영상 사용' 문구로 교체).
- 화면 녹화는 대표님 실기기 몫이라 이 지시에 포함되지 않는다. 재제출 자체도 대표님 확인 뒤에 진행한다.

## 심사 노트 초안 (영문, 붙여넣기용)

FINALiER is an iPad subtitle-editing app for video creators.

What the app does:
- Import a video from Photos or Files and transcribe speech on-device (local Whisper, no server upload).
- Edit subtitles on a timeline: cut, move, trim clips, adjust timing, and edit text.
- Import and export SRT subtitles in both directions (round-trip).
- Export an FCPXML file for Final Cut Pro.
- Speaker recognition labels who is speaking.

How to review it (no account needed):
- No login, no account, no subscription, no in-app purchase in this version. The app opens straight into the editor.
- Tap "Import" and pick the bundled sample clip (or any video in Photos) to see transcription, editing, and export.
- The attached screen recording (recorded on a real iPad, latest iPadOS) walks through: launch → onboarding → import → auto-transcription → subtitle edit → SRT/FCPXML export.

External devices / accessories:
- None required. Works with iPad alone. Apple Pencil and external keyboard are optional.

Regional differences:
- None. The same features work in all regions.

Regulated features:
- None. No medical, financial, gambling, or location-tracking features. No data collection.

## 클로드 코드 회신

확인 일시 2026-12-04, 기준 커밋 `337bd11d9` (Cut 00.03.78 (385)). 소스 읽기만 했고 빌드·기기 확인은 하지 않았습니다.

1. **펜 편집 모드: 빌드 385에 없습니다.** 385 소스에 있는 것은 획 분류 규칙 `ios/Packages/TaptionSpeechPolicy/Sources/TaptionSpeechPolicy/AIAssist/PencilStrokeClassificationPolicy.swift`와 그 테스트뿐이고, `ios/Taption/` 앱 코드에는 Pencil 입력을 받는 화면이 없습니다 (`PencilStroke|UIPencil|PKCanvas` 검색 0건). 파형 긁기·타임라인 컷·손글씨 자막 수정은 `ACTION_ITEMS.md` Phase 3 2단계(`ZIGZAG1130`)의 미착수 작업입니다. 노트에는 펜 편집을 쓰지 말고, 지금 초안의 "Apple Pencil and external keyboard are optional" 한 줄만 두는 것이 맞습니다.
2. **샘플 클립: 번들돼 있습니다.** 위치 `ios/Taption/Resources/HelpSample/`, 파일 `finalier_sample_en_16x9.mp4`, `finalier_sample_ko_16x9.mp4` (iPad용 960x540, 30fps), `finalier_sample_en_9x16.mp4`, `finalier_sample_ko_9x16.mp4` (iPhone용), 그리고 `finalier_sample_en_reference.srt`, `finalier_sample_ko_reference.srt`. 다만 **가져오기 선택 창에는 나오지 않습니다.** 도움말 튜토리얼이 예제 프로젝트로 여는 경로(`ContentViewModel+HelpPractice.swift`의 `openHelpPracticeSample`, `prepareHelpExampleProject`)로만 열립니다. 초안의 "Tap "Import" and pick the bundled sample clip"은 실제 동작과 다르므로 "Open Help and start the tutorial to load the bundled example project, or import any video from Photos"처럼 바꿔야 합니다. 도움말에서 누르는 정확한 버튼 이름은 기기 화면으로 확인하지 못했습니다.

초안에서 함께 고쳐야 할 것 (요청 범위 밖, 같은 커밋에서 확인):

- "No data collection."은 사실과 다릅니다. 385는 사용자가 동의하고 보낸 문제 신고를 PostHog로 보냅니다 (`BugReportPostHogSender.swift`, 미디어·자막·신원 없음). 개인정보 라벨도 "진단, 수집, 연결 안 됨"으로 넣기로 돼 있습니다 (`ACTION_ITEMS.md` W7). `ios/Reports/FREREL1201/result.md`의 확정 문구 "Diagnostics stay on the device unless the user sends a problem report; …"로 바꾸는 것이 맞습니다.
- "launch → onboarding"의 onboarding: 385의 `ios/Taption/UI`, `ios/Taption/UX`에 onboarding이라는 이름의 화면은 없습니다. 도움말 튜토리얼을 가리키는 것이면 "Help tutorial"로 쓰는 편이 안전합니다. 첫 실행 화면은 기기에서 확인하지 못했습니다.

남은 것: 화면 녹화(대표님 실기기), 노트 문구 확정(비야), 재제출(대표님 확인 뒤). 대표님 승인(2026-12-05, 1-a)에 따라 `done/`으로 옮겨 커밋했습니다.
