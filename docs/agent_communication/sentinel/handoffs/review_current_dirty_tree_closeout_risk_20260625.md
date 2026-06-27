DEX_REVIEW_READY
역할: 서린 (QA Auditor) | 범위: current dirty tree closeout risk audit
읽은 파일:
- `file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift`
- `file:///Users/u_mo_c/Documents/taption/ios/Scripts/compare_phase8_metrics.py`

결론 및 10줄 요약 (Closeout False-Confidence Risk):
1. **가이드선 totalFrames 리스크**: `singleEdgeMove` 제스처 내부의 `totalFrames` 정합성이 테스트 환경과 다르게 런타임에 불일치할 경우, 스냅 위치가 어긋나 드래그 종료 시 튐 현상이 여전히 은폐될 수 있습니다.
2. **포커스 follow 리스크**: 재생 중 편집 자막의 `.bottom` 정렬을 강제했으나, 1) 키보드 높이에 가려진 off-screen 묻힘, 2) 자막 전환 시 스크롤이 위아래로 진동하는 뷰포트 지터(Jitter) 현상을 자동화 UI 테스트에서 검증하지 못해 합격으로 오판할 위험이 큽니다.
3. **Phase8 스크립트 무결성 리스크**: `compare_phase8_metrics.py`가 허용하는 `OPTIONAL_LESS_OR_EQUAL_TOLERANCES` (예: rebuild/realloc +1.0, frame trace +10.0 오차)로 인해, **실제 static geometry 캐시가 깨지고 buffer가 재할당되는 성능 Regressions가 발생했음에도 스크립트에서 PASS 처리될 수 있는 False-Pass 리스크**가 있습니다.
4. **테스트 윈도우 시간 축 리스크**: `TaptionUITests.swift`에서 `addingTimeInterval(-1 ~ +1)` 오차 윈도우를 사용해 로그를 병합하므로, 테스트 기동 전후의 stale/warmup 노이즈 데이터가 p95 메트릭에 섞여 측정의 재현 신뢰성을 오염시킬 수 있습니다.

덱스 확인 포인트:
- `compare_phase8_metrics.py` 실행 시 tolerance 마진 하향 조율 및 재생 시 scroll center lock의 튀는 Jitter 실기기 육안 검증 필수.
