# Taption 00.03.30 (334)

- Release app version: `00.03.30`
- Document version: `00.03.30-ios`
- App build number: `334`
- Request: `ALL015R481`. 기존142개 미완료 항목과 연결된 구현·검증, main 커밋/푸시, iPad/iPhone 검증, TestFlight Internal 및 클라이언트 설치 확인. App Store 공개 심사 제출은 제외한다.
- Candidate source: 버전 checkpoint를 포함하는 main 커밋. 전체 SHA와 clean 상태는 `ios/Reports/ALL015R481/candidate334-commit.json`에 기록한다. 이후 문서 전용 커밋은 새 설치 소스가 아니다.

## Changes

- 저장한 playhead를 비동기 player 준비 전에 초기 presentation에 반영해 재열기 후 위치가0으로 돌아가지 않도록 수정했다.

- 파일이 존재하는 단일 클립 프로젝트를 콜드 재열기할 때, 직접 원본 경로가 선택되지 않았다면 명시적인 composition 준비를 실행한다. 저장 프레임·자막·컷 및 출력 identity 판정은 유지한다.
- 원본 파일/Photos 영상을 연결하지 못하면 이전 player·파형·미디어 준비 작업을 동기 정리한다. 새 프로젝트의 자막·프레임·Photos 식별자는 유지하고 늦은 이전 결과를 거부한다.
- 시간 팝업과 iPhone 더보기 팝업의 입력 영역을 영상 제스처에서 제외한다.
- 프로젝트 삭제를 intent/commit 기록 및 native 문서/assets 임시 보관으로 처리한다. 미완료 삭제를 복구하고 손상·불명확한 보관 상태에서는 원본과 최근 항목을 보존한다. 외부 SRT/MOV와 공유 원본을 삭제하지 않는다.
- Photos 프로젝트를 이름 충돌로 가져올 때 검증된 프레임·cue/binding sidecar identity를 새 이름에 맞춰 원자적으로 다시 저장한다.
- 자동자막 저장 시 STT1/STT2 선택 순서·전체 비교를 전역 설정으로 저장하고 모델 복원 뒤 검증한다. 큐 작업자는 전역 기본값을 덮어쓰지 않는다.
- STT2 캐시 해제를 실제 설치된 다른 보조 모델로 제한해 STT1 준비 취소를 방지한다. 다운로드와 인식 진행률을 분리하고 후처리가 끝나기 전에100%를 게시하지 않는다.
- 큐 미리보기의 현재 파일명·원본·파형을 함께 게시한다. CUT 출력의 실제 진행률과 최종 저널 저장 후 완료를 시스템 계속 작업에 전달하며 취소 뒤 갱신을 거부한다.
- 자막 병합의 화자/아바타 메타데이터와 비어 있는 위치를 보존한다. B-frame/비영점PTS 검사를 추가하고 편집 성능 분석기가 현재39개 항목을 수용하도록 수정했다.
- 도움말 Files 준비/녹화 handshake 및 테스트 앱 타입 경계를 제한적으로 조정했다. 테스트 앱 자동 실행의 signal11은 아직 해결이 입증되지 않았다. 기본 컷 엔진·공개 저장 형식·큐 전체 파일별 출력/3종 다중 선택/SRT 기본 계약은 유지한다.

## Evidence status

- R12 정확3selector/5case PASS·실패/스킵0: 중간45/끝90 저장 위치가 비동기 준비 뒤 유지되며 누락원본2경우·resident waveform도 통과했다. `focused-r12-selector-verdict.json`.
- 333 main/원격 `ac6e5f232b6c829e0348398170eeeb10285bdb25`, Debug 빌드·서명·양기기 설치/full SHA readback PASS. iPhone 재생/저장 입력은 PASS, 저장 playhead90→0은 별도 재현되어334 수정 대상으로 분리했다. archive/upload은 하지 않았다.

- 이전332 main/원격 SHA `181ba3526ac5810620aca90e74059bc3fcc0df17`, canonical Debug 빌드/서명, iPad/iPhone 설치/full runtime SHA readback PASS. archive/upload은 하지 않았다.
- R11 정확3selector/4case PASS·skip0·누락0: 단일clip cold model→player ready 및0–29/30–90자막, 파일/Photos 누락 정리2경우, resident waveform 보존. `focused-r11-selector-verdict.json`.
- 불변 소스의 집중 근거를 재사용한다: R1 병합7/캐시8, R2 설정34/미리보기4/B-frame 관련검사, R3 18/18, R4 팝업/기하2/2, R5 삭제복구10/10, R6 진행률2/2, R8 저장소11/11, R10 원본누락2경우 PASS. 정확 selectors/해시/xcresult는 `ios/Reports/ALL015R481/`에 있다.
- 332 iPad Device Hub: 이전512초영상/파형이 있는 상태에서 원본 없는 독립 Photos 프로젝트를 가져와 이전 미디어가 제거되고 새845자막159,291프레임은 유지됨을 확인했다. `missing-source332-verdict.json`.
- 331 Device Hub: 자동자막 설정 변경 저장→콜드 복원→변경없음 로그, 음량 표준화 토글, 시간 팝업 프레임 탭을 확인했다. iPhone에서90프레임 영상/SRT 재생·1프레임 무음·Undo/Redo 및 저장 경계를 확인했다. 332 콜드 재열기 player 결함은 333에서 수정하고 콜드 재열기·재생·저장 재열기를 실기기에서 확인했다. 별도 저장 위치 초기화는334에서 수정했다.
- 330 기준선: 동일0092 사본42.926초·Large/Turbo 전체비교·VAD ON/CUT OFF 5회20.657–22.211초, p50 21.472/p95 22.096초. 새 후보 개선율이 아니다. 실제 preparing 실패→재시도1회→다음완료, 인식중 pause→cold복원→명시resume→SRT,3항목 SRT/3종출력과 독립프레임/PTS/오디오/알파 근거도 당시 설치본으로 유지한다.
- Beta332 자동계획은 signal11·완료0/assertion0. 331 IPS의 editorCanvasView stack-guard와332 결과를 구분한다. 도움말 step02는 simulator Files 로딩으로 clip 실패이며28개 안내 실제동작은 미완료다.
- 334의 버전검사·빌드/서명·main/원격·설치/readback·실기기 동작·archive·업로드·Apple 처리·Internal 가시성·TestFlight 설치는 각각 완료 후 후보 증거 파일에 기록한다. 앞 단계가 다음 단계의 통과를 뜻하지 않는다.

## Candidate-specific unproved gates

- 334 iPhone 콜드 재열기 후 비동기 준비가 끝난 상태에서도 저장 위치가 유지되는지 검증한다. 333의 단일 클립 재생과 live player에서 더보기 저장·닫은 뒤 영상 탭 복원은 확인했다.
- 큐 파일/파형/실시간 자막 전환, CUT 진행/완료/취소, 혼합 완료/미완료 재사용/새 생성 및 복수출력, 독립 프로젝트 사본 삭제·복구.
- 같은0092 설정 최소5회 및 최초 준비 분리, 양성gap 품질·34–37초 누락·실제청취·장시간 peak메모리/발열. 서로 다른설정/기기/캐시를 개선율로 합치지 않는다.
- i7 20개와 별도21개, 정확20분/29:56/120,000프레임 초과원본의 접근/완주, 전체 편집/출력·도움말28개 실제동작·언어/테마/접근성 및 Debug/Release 편집지연은 temp/test의 세부조건을 유지한다.
- 외부키보드·실제SD제공자·대표님 직접손가락/트랙패드·청취는 해당환경이 필요하다. FilmCraft는 제한비교 실험이며 기본엔진 채택이 아니다.
- 원본·사용자프로젝트·원래큐는 보존하고 독립사본으로 검증한다. 재현된 제품 데이터손상·저장복구실패·크래시는 배포전에 해결·새후보로 검증한다.
