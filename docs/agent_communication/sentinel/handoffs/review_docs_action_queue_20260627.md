DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: docs action queue consolidation changed files
읽은 파일:
- [docs/ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/ACTION_ITEMS.md)
- [docs/workflow_operations/AGENT_HARNESS.md](file:///Users/u_mo_c/Documents/taption/docs/workflow_operations/AGENT_HARNESS.md)
- [docs/real_device_testing/README.md](file:///Users/u_mo_c/Documents/taption/docs/real_device_testing/README.md)

결론:
개발 문서화 및 완료 액션 큐의 정리 상태를 검토하여, (1) 루트의 오래된 임시 planning 문서 가리키기로 인한 오정합 위험(Document Routing Risk), (2) 완료된 빌드 증거와 라이브 TODO 간의 중복 서술 위험(Consolidation Mismatch), (3) 릴리즈 바이너리에 베타 테스트 설정이 포함되는 배포 유출 위험(Release-exclusion Leak)을 식별하고 가이드라인을 정립했습니다.

findings:
1. **오래된 루트 planning 문서 참조로 인한 링크 정합성 훼손**
   - **위험**: 개발용 reference 문서(`README.md` 및 `AGENT_HARNESS.md` 등) 내부에 여전히 레포지토리 루트의 임시 planning 파일인 `implementation_plan.md` 이나 구버전 유산인 `ORIGINAL_REQUEST.md` 를 가리키는 하이퍼링크가 남아 있을 경우, 개발 단계에서 과거 데스크탑 사양이나 철 지난 iOS 빌드로 오역 롤백되는 **문서 엉킴(Link Churn)** 리스크가 큽니다.
   - **대책**: 모든 활성 개발 기획 및 TODO 포인터는 `docs/planning_queue/ACTION_ITEMS.md` 와 `docs/workflow_operations/HANDOFF.md` 로 귀속 고정하고, 루트의 임시 planning 아티팩트(`implementation_plan.md`, `task.md`)들은 작업 완결 즉시 디스크에서 소거해야 합니다.

2. **완료 항목 아카이빙 및 LIVE 큐 간의 격리 정합성**
   - **위험**: `ACTION_ITEMS.md`는 live execution queue만 유지해야 하나, 이미 핫픽스로 완료 통과한 마일스톤(NLE C78, C88 등)의 증거 레코드가 완전히 삭제되지 않고 LIVE 큐에 중복 기재되어 있으면 개발자의 리소스 낭비와 의사 성공 혼선(Consolidation Mismatch)을 유발합니다.
   - **대책**: 통과한 NLE/Whisper/STT/AV1 완료 증거는 `docs/complete_action_item.md` 로 즉시 이관 및 아카이빙하고, `ACTION_ITEMS.md` 에는 오직 미해결 라이브 큐(monetization proof, release closeout 등)만 고립시켜 트래킹해야 합니다.

3. **실기기 자동검증의 릴리즈 배제 무결성**
   - **위험**: `BetaDeviceTestRunner.swift` 는 `#if DEBUG` 컴파일러 플래그로 보호받고 있으나, `TAPTION_BETA_DEVICE_TEST` 플래그가 Info.plist 또는 Xcode Build Configuration 상에 하드코딩 유출되어 릴리즈 프로덕션 빌드에 포함되면 실기기 사용자의 정상 기동을 방해할 우려가 있습니다.
   - **대책**: Xcode Build Phase 의 'Compile Sources' 목록과 'Copy Bundle Resources' 단계에서 `test` 폴더 내의 러너 파일 및 관련 스크립트 리소스들이 `Release` 빌드 시점에 물리적으로 완전히 제외(Release-excluded)되도록 빌드 타겟 종속성을 가드해야 합니다.

defer:
- 과거 구버전 릴리즈 노트 문서들 전체를 기계적으로 통합 및 리팩토링하는 작업은 리소스 낭비 예방을 위해 보류(defer)합니다.

덱스 확인 포인트:
- **루트 Planning 파일 자동 청소**: 핫픽스 세션 종료 및 handoff 완료 판정 즉시, 덱스 브릿지가 루트 디렉토리의 임시 아티팩트(`implementation_plan.md`, `task.md`)를 디스크에서 자동 삭제하도록 스크립트 트리거에 포함시킬지 여부 결정 필요.
