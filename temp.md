# temp.md — 미완료 구현 큐

`temp.md`에는 소스 구현이 남은 항목만 유지합니다. 실기기·TestFlight·출력 픽셀·VoiceOver·성능·thermal 검증은 `test.md`가 소유하며, 완료 이력은 Git과 `ios/Reports/`에서 확인합니다.

## 우선순위 1 — Subtitle Learning 실제 학습 경로

- [ ] `AL8R4M2Q7V` Mac 학습기와 iPad artifact 소비 경로를 완성합니다.
  - Mac trainer의 iPad dataset 입력과 서명·해시 검증된 import envelope 생성은 완료했습니다.
  - iPad에서 활성화된 Boundary/Timing 및 LLM Adapter를 실제 proposal runtime에 연결하고, 취소·재개 가능한 Mac job 교환을 완성해야 합니다.
  - 불변 조건: canonical 자막과 frame truth는 기존 deterministic editor만 변경하고, 학습 결과는 검토 가능한 proposal로만 제공하며 raw media를 불필요하게 보존하거나 전송하지 않습니다.
