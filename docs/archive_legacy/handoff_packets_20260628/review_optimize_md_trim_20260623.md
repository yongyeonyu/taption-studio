DEX_REVIEW_READY
역할: 서린
범위: optimize.md trim
읽은 파일: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
결론: ADOPT (채택 및 문서 가이드라인 제시)

findings:
- **문서 축약 시 False Confidence (거짓 확신) 유발 요인**:
  1. **기각된 실험 이력(Rejected Experiments)의 소실**: `optimize.md` 내에는 "MTLRenderPipelineState 프리웜", "즉시 draw 병합", "GPU 버텍스 정규화" 등 시도했다가 성능이 regressed되어 기각된 이력들이 포함되어 있습니다. 이를 무조건 삭제하면 후속 작업자나 다른 에이전트가 동일한 결함 있는 접근법을 다시 도입하여 동일한 회귀 버그를 만들거나, "이건 아직 테스트 안 해봤을 것이다"라는 오판(False Confidence)을 낳기 쉽습니다.
  2. **벤치마크 및 계측 참조 원점의 상실**: 각 패치 통과 마다 기록된 `Seq/Noad Metric p95` 및 `.xcresult` 파일 식별 정보는 성능 향상의 확실한 증거 체인입니다. 이를 단순히 지우면 나중에 미세한 성능 저하가 일어났을 때 복구 기준점이 없어집니다.
- **반드시 유지해야 할 Proof Boundary (검증 경계)**:
  1. **Default Switch Gates (절대 평가 기준)**: Metal을 디폴트로 활성화하기 위한 10대 통과 기준(실기기 120Hz 재생 p95 frame-drop <= 8.33ms, CPU p95 15% 감축, Apple Pencil 첫 접촉 레이턴시 <= 16.7ms 등)은 타협 없이 그대로 유지되어야 합니다.
  2. **Rollback & Fallback Protocol**: Metal 렌더링에 문제가 있을 때 즉시 `swiftui` 백엔드로 복귀할 수 있는 조건(feature flag `AISS_TIMELINE_RENDER_BACKEND=swiftui` 및 `AISS_TIMELINE_UIKIT_INPUT_OVERLAY` 롤백 조건)은 제품 안정성의 최종 보루로 유지해야 합니다.
  3. **실기기(iPad) vs 시뮬레이터 검증의 독립성 명시**: 시뮬레이터의 0-drop/60Hz 결과가 ProMotion 120Hz 실기기 입증을 대체하지 않는다는 엄격한 문장들이 유지되어야 합니다.

defer:
- **문서 축약(Trim) 권장 템플릿 제안**:
  * 완료된 개별 패치의 상세 로그 설명("First patch proof... Sixth patch proof...")은 제거하되, 각 단계의 **[최종 도달 커밋/체크포인트]**와 **[기각/실패한 하위 기법 목록(Anti-Patterns)]**을 간략한 한 줄 테이블이나 리스트 형식으로 압축 보존할 것을 권장합니다. (예: `docs/planning_queue/waste_action_item.md`나 `docs/planning_queue/complete_action_item.md`로 아카이브 이관 연동)

덱스 확인 포인트:
- 축약된 `optimize.md`를 편집할 때, 기존에 작성된 `docs/quality_validation/test_result.md` 내의 11/13인치 sequential metrics 기록과의 일관성이 어긋나지 않는지 덱스가 최종 병합 전 교차 대조해야 합니다.
