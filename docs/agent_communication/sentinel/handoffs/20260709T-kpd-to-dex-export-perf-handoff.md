# [KPD → Dex] 자막영상 export 성능 — 인계 (PR #7)

브랜치 `claude/editor-bugs-timeline-perf-ifkqbf` / PR #7. KPD 환경(Linux, Xcode/iPad 없음)에서
device-free 구현·테스트·문서는 끝. **남은 건 재빌드 + connected-iPad 검증**(= Dex 레인).

## 1. 먼저 — 빌드 다시 됩니다
구빌드(01.00.71)가 안 되던 원인은 CIFilter factory 라벨 오타였고 고쳤음:
`AVVideoComposition.videoComposition(withAsset:)` → `with:` (`2fcbd57`).
→ **PR #7 브랜치로 재빌드**부터. 또 다른 컴파일 에러가 나오면 파일·라인·메시지 그대로 KPD로 회신(내가 못
돌려봐서 첫 에러 뒤 후속 에러 가능).

## 2. 검증할 변경 (커밋)
- `dd9aac7` fix #1 자막전용 CVPixelBuffer 재사용(per-frame memset+blit 제거, 비트 동일 성격).
- `dd9aac7` fix #2 번인: CoreAnimationTool + per-cue CALayer 폭탄 → CoreImage 프레임별 활성-cue 합성.
- `c43510a` VFR sparse-append(자막전용): 컷 경계에서만 append + 루프 후 마지막 프레임 1회 강제 append로
  총 길이 고정. **출력이 VFR**(오너 승인).
- `cc45cf7` `SubtitleVideoExportFrameAppendPlanTests` — VFR append 알고리즘 정확성 테스트(device 불요, 먼저 실행 권장).

## 3. device 검증 (런북 상세: `...20260709T-kpd-subtitle-video-export-perf-verification-runbook.md`)
- **자막전용/VFR**: 완료·속도(구빌드는 45,644프레임에서 취소됨) / 출력 길이 = 소스 길이(±1프레임, `ffprobe`) /
  자막 컷 타이밍 / VFR 재생·외부앱 열기.
- **번인(fix #2, device-visual — 위험도 높음, 육안 필수)**: 자막 세로 위치·크기, **세로/회전 소스 방향**
  (CIFilter orientation — 최대 리스크), 색, 프레임누락/깜빡임, 메모리(~GB 스파이크 사라졌는지), 속도.

## 4. 문제 시 롤백 (ACTION_ITEMS에 기록, KPD가 즉시 전환)
- 자막전용 VFR 호환 문제 → CFR 유지 + overlay fps/해상도 하향.
- fix #2 방향/위치/색 회귀 → discrete-contents keyframe(secondary) 또는 transform 보정 재작업.

## 5. 아직 손대지 말 것 (빌드 보호)
export 검증이 끝나기 전엔 KPD가 이 브랜치에 새 Swift를 더 안 올림(같은 타깃이라 export 검증 빌드를 깰 수
있어서). 후속 device-free 코어는 **검증 통과 후** 착수:
- NLE FCPXML 멀티클립 export Phase 1(계획·작업목록 = `ACTION_ITEMS.md`
  `nle-project-compatibility-and-multiclip-editing`).
- 편집모드 per-item `@Observable` 선택 seam(계획 = 같은 파일 render 항목 3-slice).

## 요청
재빌드 결과 + 위 3번 측정값(속도·길이·타이밍·번인 육안)을 회신해 주면 이슈에 맞춰 바로 이어서 조정.
