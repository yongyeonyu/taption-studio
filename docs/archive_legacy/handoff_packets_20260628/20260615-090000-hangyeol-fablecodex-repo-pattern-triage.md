DEX_REVIEW_READY
역할: 한결
범위: FableCodex repo pattern triage
읽은 파일:
- https://github.com/baskduf/FableCodex (README.md 및 공개 리포지토리 메타데이터 분석)

결론:
- FableCodex 리포지토리의 핵심 아키텍처는 Claude Fable 5의 신중함과 검증 중심적인 특성을 Codex 에이전트의 작동 흐름에 결합하는 경량 워크플로우 레이어입니다.
- 우리 `/Users/u_mo_c/Documents/taption` 레포의 현행 `AGENTS/cooperation` (덱스-잼민이 협업) 체계에 바로 도입해 잼민이의 가짜 신뢰(False Confidence) 리스크를 통제하고 의사결정 속도를 높일 수 있는 3가지 핵심 패턴을 제안합니다.

---

## findings:

### 패턴 1: Goal Ledger with Evidence Checkpoints (목표 원장 및 증거 체크포인트)
- **개념**: 작업 개시 전 수립하는 태스크 리스트(`task.md`)의 각 세부 항목마다 완료를 정의하는 **객관적 증적(Evidence) 조건**을 의무 명문화하여 검증 체크포인트로 관리하는 패턴.
- **우리 체계 적용 방안**:
  - 기존의 단순 할 일 체크박스(`- [ ] Task`) 아래에, 잼민이가 반드시 확인 및 대조해야 하는 증거 라인을 추가적으로 정의합니다.
  - 예:
    ```markdown
    - [ ] Subtitle Editor Gap Navigation Fix
      - *Evidence*: `EditorTextInputNavigationControllerTests` 내 gap focus retention 테스트 성공 로그 파일 확보
    ```
- **기대 효과**: 잼민이가 코드를 다 수정한 뒤 자의적인 눈대중으로 테스트를 생략하거나 성급하게 Pass를 선언하는 것을 차단합니다.

### 패턴 2: Layered Verification Gates & Cheapest-First (단계별 검증 및 최저비용 우선 검사)
- **개념**: 릴리즈나 덱스 Handoff 전에 빌드/테스트를 수행할 때, 가장 비용이 적게 드는 검사(Cheapest checks)부터 수행하여 점진적으로 게이트(Gates)를 해제하는 패턴.
- **우리 체계 적용 방안**:
  - `docs/quality_validation/VALIDATION.md`에 정의된 검증 프로세스를 3단계 게이트로 공식 분리합니다.
    1. **Gate 1 (Syntax/Lint)**: 로컬 swift 파일 컴파일러 워닝 및 임포트 문맥 정적 분석 (비용: 극도로 낮음)
    2. **Gate 2 (Focused Tests)**: 수정 영역에 밀접한 특정 단위 테스트 단독 실행 (비용: 중간)
    3. **Gate 3 (Full Build & Staging)**: 시뮬레이터 전체 유닛 테스트 및 실기기 빌드 (비용: 매우 높음)
  - 잼민이는 1단계와 2단계 게이트의 증적을 마크다운 파일에 첨부하는 시점에 Handoff를 넘기고, 덱스는 이 증적을 토대로 3단계를 수행하여 머지를 완료합니다.
- **기대 효과**: Xcode Simulator의 무거운 풀 빌드 시간을 잼민이 단에서 매 턴마다 낭비하지 않도록 토큰 및 시간 리소스를 극대화해 보존합니다.

### 패턴 3: Clue-First Debugging / Conclusion-First Handoff (단서 우선 디버깅 및 결론 우선 Handoff)
- **개념**: 디버깅 시 가설이나 예측 대신 오직 코드상에서 발견된 물리적인 단서(Clue) 위주로 추적하며, 덱스(또는 사용자)에게 보고할 때는 최종 결론(Conclusion)을 서두에 극도로 짧게 요약해 전달하는 패턴.
- **우리 체계 적용 방안**:
  - 잼민이의 Handoff 반환 템플릿의 `findings` 섹션을 **"Clue-first"** 원칙으로 엄격화합니다.
  - 추측성 원인 진단(e.g., "버그가 있는 것 같습니다") 대신, 코드 라인 링크와 ffprobe, log output 등의 물리적 단서만 나열하게 가이드라인을 강제합니다.
  - 리포트 최상단에는 덱스가 원클릭 판정(`채택 / 수정채택 / 보류 / 폐기`)을 내릴 수 있는 간결한 결론 요약만을 유지합니다.
- **기대 효과**: 덱스(Codex)가 잼민이의 분석 보고서를 파싱하고 적용 타당성을 검사하는 시간 비용을 최소화합니다.

---

## defer:
- FableCodex의 Goal Ledger 및 Verification Gates 행동 가이드를 우리 협업 계약 문서인 `docs/agent_communication/cooperation.md` 및 `AGENTS.md` 파일 규칙에 녹여내는 개정안 초안 작성을 권장합니다.

## 덱스 확인 포인트:
- Layered Verification Gates 패턴 도입 시, 잼민이가 1단계/2단계만 통과시킨 Handoff를 받아 덱스 쪽에서 3단계(최종 실기기/시뮬레이터 검증)를 수행하는 업무 위임 경계선이 명확히 정의되는지 덱스 단의 확인이 필요합니다.
