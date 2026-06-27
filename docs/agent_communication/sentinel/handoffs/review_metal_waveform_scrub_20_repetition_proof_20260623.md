DEX_REVIEW_READY
역할: 서린
범위: Metal waveform scrub 20-repetition simulator proof
읽은 파일: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md), [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md)
결론: ADOPT (채택 권고)

findings:
- **waveform scrub 과 global canvas scrub 의 구분점**:
  1. **파형 컬럼 캐시 메모이제이션(Memoization Hit/Miss) 부하**: 기하 구조만 그리는 글로벌 캔버스와 달리, 웨이브폼 스크럽은 화면에 유입되는 `DetailedWaveformColumnMemo` 캐시 룩업과 가시 영역 외부 오디오 피크 데이터 로드로 인한 GPU 버퍼 맵 교체 및 텍스처 업로드 비용이 극대화됩니다.
  2. **VAD 오버레이 및 반투명 블렌딩 연산**: 스피치 영역 오버레이(`VADSpeechOverlayView`)와 파형 컬럼들이 매 프레임 복합적으로 오프셋 변환되어 렌더링되므로, Metal 셰이더 단의 텍스처 블렌딩(Blending) 비용 및 CPU-to-GPU 트래픽이 크게 발생합니다.
- **너무 강하거나 약한 Assertion의 위험 분석**:
  * **너무 강한 Assertion (Over-assertion)**:
    - 스크럽의 최종 프레임 안착 위치나 오디오 피크 캐시 힛트율을 오차 없이 100%로 고정해 Assert하면, 드래그 마우스 가속도 차이나 초반 로딩 시차(Cold Start)에 의해 테스트가 불필요하게 실패하는 깨짐(Flaky Test)이 발생합니다.
  * **너무 약한 Assertion (Under-assertion)**:
    - 단순 "크래시 무" 혹은 "화면 리프레시 발생" 정도만 확인하면, 파형 데이터가 갱신되지 않아 빈 타일(Blank columns)로 그려지는 렌더 불일치나, 캐시 인덱스 작동 실패로 매번 오디오 피크를 중복 디코딩하느라 CPU를 과도하게 점유하는 성능 병목(Silent Hitch)을 잡지 못합니다.
- **시뮬레이터 검증의 False-Confidence (거짓 확신) 및 실기기 대체 불가 기준**:
  - Mac GPU의 쾌적한 에뮬레이션 자원 하에서는 20회 웨이브폼 스크럽이 부드럽게 통과되더라도, 120Hz 실기기와 Pencil의 미세 지터 터치 조합은 파형 드로우 호출량을 2배로 증가시켜 디스플레이 버퍼 포화를 일으키기 쉽습니다. 따라서 `docs/quality_validation/test_result.md`에 `[Simulator Waveform 20-rep Stress: PASS]`가 있더라도, `[Real iPad 120Hz 20-rep Waveform Scrub/Hitch Proof]`는 완전한 독립 수동 게이트로 격리 유지되어야 합니다.

defer:
- **Assertion 설계 및 확인 포인트 제안**:
  1. **Playback/Scrub Frame Shift Assert**: 스크럽 종료 후 플레이헤드가 최종적으로 다른 범위로 이동(frame shift > 0)하여 실질적 위치 갱신이 일어났는지 모델 변화를 확인합니다.
  2. **Waveform Cache Hit Rate Bounds Assert**: 캐시 힛트율을 절대값이 아닌 하한선(예: `hit_rate >= 90.0%`) 범위로 Assert하여 테스트 유연성을 확보하고 cold start 예외를 가드합니다.
  3. **VAD Primitives Mount Verification**: 스크럽 도중 VAD 스피치 오버레이의 Metal 프리미티브 드로우 콜이 누락 없이 정상 반영되고 있는지 render sample target으로 교차 검증합니다.
  4. **Instruments allocations (Zero Leak) UUID 기재**: 실기기 20회 웨이브폼 스크럽 완료 후 GPU 텍스처 메모리 Leaks가 없음을 확인하는 검증 필드를 필수 유지할 것을 제안합니다.

덱스 확인 포인트:
- `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS`가 꺼진 default 벤치마크 환경 하에서도 파형 렌더 틱의 CPU 분산 버퍼 업데이트 및 뷰포트 메모이제이션 룩업 성능 델타를 trace 로그로 확인해야 합니다.
