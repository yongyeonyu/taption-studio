# Taption 00.03.09 (313)

- Release app version: `00.03.09`
- Document version: `00.03.09-ios`
- App build number: `313`
- Request: `CUT011P388`. 현재 컷 지연 수정의 main 커밋·푸시 후 iPad 설치와 편집 복귀. 이후 성능 작업은 시뮬레이터에서 진행한다.
- Candidate source: `e57a8c13de0a48e201bf1661a7fc9d4b6402b202`. 정확한 SHA와 동결 해시는 `ios/Reports/CUT011P388/candidate-313.json`에 기록한다. 이후 결과 문서 커밋은 설치 소스와 구분한다.
- Delivery scope: main commit/push, connected iPad install, version/source readback and project preservation. TestFlight 및 새 iPad 전체 분석은 포함하지 않는다.

## Changes

- 4096프레임보다 긴 컷 분석은 4096 소유 프레임과 256 문맥 프레임의 기존 순차 구간 경로로 진행해 전체 준비가 끝나기 전에 경계를 게시한다. 명시적 whole_cache 실험은 120000프레임 이하에서 유지한다.
- 시작 시 열 회복 유예로 낮아진 우선순위가 긴 작업 전체에 고정되지 않도록 매 구간/분석 단계에서 현재 자원 예산을 반영한다. 이전 coordinator의 우선순위 기부를 막고 취소 시 실제 worker 종료를 회수한다.
- 열·메모리·전력·상호작용 제한, 봉인 엔진/API·원본 FPS·프레임·자막 문구/저장 형식을 유지한다.
- VAD 내부 검사 생략 요청 CUT011V389는 후속 시뮬레이터 작업이며 이 후보에 포함하지 않는다.

## Evidence status

- r2 집중 검사 exact32 중31 PASS/1 FAIL. 실패는 변경된 기본 경로의 이전 기대값이었으며 해당 기대값을 수정했다. r3에서 이 selector와 전체→분할→분할→전체 encoded 영상 대조 exact2/2 PASS·누락/스킵0을 확인했다. 서로 다른 최종 통과 selector는33개다.
- 실제 worker의 background→userInitiated→background 전환, 회복 유예/자원 제한, 취소와 오류 전파, encoded 영상의 경계·누락 sample·nonzero PTS 검사 통과. `focused-r2-selectors.json`, `focused-r3-selector-verdict.json`.
- 동일8704프레임/+10 시뮬레이터 ABBA에서 경계4개는 모두 원래 프레임과 일치했다. 첫 경계 평균91.875→50.360초, 전체 평균91.882→111.704초다. 첫 표시가 빨라졌지만 이 fixture의 전체 시간은 늘었으므로 전체 성능 개선 PASS로 보고하지 않는다. `controlled-abba-r3.json`.
- 새 버전 checkpoint exact1/1 및 버전/문서 검사는 PASS다. 기기 build/서명·설치·실행과 앱 도움말의313/전체SHA readback도 PASS다. 기존312의 검증을313 물리 동작으로 사용하지 않는다.

## Candidate-specific unproved gates

- 대표님 편집 복귀 요청으로313 iPad 전체 컷 성능·메모리·발열 및 실제 원본222경계 비교는 미검증이다. 추가 최적화와 새VAD 정책은 시뮬레이터만 사용한다.
- STT011Q387의312 컷 실행은 대표님 요청에 따라 정상 중지·저장 후 앱 교체한다. 완료된 컷 결과로 표시하지 않는다. 기존 검수본과 원래 프로젝트·57/78큐를 보존한다.
- 이전312 자막 생성은596.162초·460문구이며 검수본과 문자 차이16.676%로 기존8.585%보다 커 전체 품질 개선PASS가 아니다. STT2/빈 구간 복구는thermal gate로 실제 미실행이다. NLE 음성 시간 차이·VAD 실패·사람 청취 검증은 STT011Q387에서 유지한다.
- 근거: `ios/Reports/CUT011P388/`, `ios/Reports/STT011Q387/`, `test.md`.

- 313 전달 완료: clean main 후보 `e57a8c13de0a48e201bf1661a7fc9d4b6402b202`를 정상 푸시하고 원격 SHA를 확인했다. canonical 기기 build exit0·서명 deep/strict PASS, 설치/실행 exit0. CoreDevice와 도움말이00.03.09(313)/전체SHA를 반환했다. UI RemoteControl exact1/1 PASS 뒤 명령38830 quit로 화면 자동화를 종료했다. 현재 앱은 정상 Home이며 이후 iPad를 조작하지 않는다. 설치 전후 프로젝트430파일과 큐57/78의91파일 모두 바이트·해시 일치·누락/추가/변경0이다. `built-app313-readback.json`, `installed-source313-readback.json`, `preservation-install313-verdict.json`. iPad 성능 개선 검증은 수행하지 않았다.
