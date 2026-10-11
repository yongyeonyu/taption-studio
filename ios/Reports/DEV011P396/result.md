# DEV011P396 · 00.03.10 (314) iPad 전달 결과

2026-10-11 KST. 설치·버전/SHA 읽기·집중 입력 검증 및 원래 프로젝트 복귀를 완료했다. 검증 가능한24개 동작은 PASS이며, 아래 미입증/추가 관측을 포함한 모든 편집 상황의 성공을 뜻하지 않는다.

## 후보와 실행

- 설치 후보/main 원격: `157c3beb529650cdec3c2f69bf585b4903a54b97`. 구현 기준 `fe017990e`에서 버전 소유자만00.03.10(314)로 변경해 커밋·푸시하고 clean을 읽은 뒤 빌드했다. 이후 결과 문서 커밋은 설치 소스가 아니다.
- `build_xcode27_device.sh` exit0, codesign strict/deep PASS, CoreDevice 설치/launch/version314 PASS. 정상 앱 Help에서 전체 후보 SHA를 읽었다. `built-app314-readback.json`, `install314.json`, `installed-source314-readback.json`.
- 314 checkpoint `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` exact1/1 PASS, 실패/누락/스킵0. 동결된 기존15파일의58개 집중 검사와32개 시뮬레이터 검증을 재사용했다. 최종38개 동결 소스 해시도 일치한다. 재사용 결과를 새 실행으로 세지 않는다.
- iPad14,6 / iPadOS27.0.1, 연결 방식localNetwork. 새 UI build-for-testing exit0, 동결 test-without-building의 `TaptionUITests/RemoteControlUITests/testRemoteControlSession()` exact1/1 PASS, 실패/누락/스킵0, quit39664/프로세스 exit0. 모든 Xcode 실행은 owner-aware lock을 사용했다.

## 실제 iPad 검증

사용자가 제공한3.453333초 HEVC 화면 녹화와 별도 한글·이모지·여러 줄 자막을 사용했다. 실제 decoder를 켰으며 원본 프로젝트에는 시험 입력을 하지 않았다. 테스트 입력은87프레임/약25.202429fps로 가져와졌다. 30분 원본의 컷 정확도나 ASR 검증은 아니다.

| 동작 | 관측과 판정 |
| --- | --- |
| F2 편집 / 위·아래 / Enter | 수신 HID59로 편집 진입, 위는 텍스트 처음·아래는 끝, Enter 종료. 일반 모드 위·아래는 자막1↔2 이동. 실제 텍스트와 선택 상태로 확인. |
| Shift+Enter | `B한`과`글` 사이에 개행1개와 입력한`K`가 들어감. 자막3행·편집/포커스 유지, 분할 없음. |
| Shift+←/→ | 일반/편집의 이전·다음 팝업, 확정 전3행 유지, Enter 확정2행·Undo3행. 첫/끝에 이웃이 없으면 팝업 없음. 터치 취소 후 같은 자막에`Q` 입력 가능. |
| 실제 Esc | 39656에서 실제 합치기 팝업과 hittable을 확인한 뒤 대표님이 물리 Esc로 닫힘을 확인. 11:54:09.289Z/402Z began/ended 수신, 39657 팝업 없음과 전후 native screenshot 일치. |
| 소프트 키보드5버튼 | 백스페이스·왼쪽·줄바꿈·오른쪽·스페이스 순서/44pt. 실제 탭의 중간 개행·삭제·공백 및 원문 복귀를 확인. 자막3행·포커스·키보드높이498 유지. |
| 이전/다음 경계 | 자막·무음·영상 끝 F30→60→87→60→30→0. 첫 자막 안에 실제 NLE clip edge F15를 만든 후 일반 F0→15→30→15, 편집 F30→15. 편집/키보드 유지, 새 자막 없음. |
| 끝 글자 분할 | 기존 debug entry의 지정 F18을 유지한 채 실제`>` 버튼으로 끝 글자 이동, 오른쪽 빈 텍스트 확인 후 확정. 원문0–18 + 무음18–30, 인접 자막30–60 유지,3→4행, `New subtitle`0. Undo4→3/Redo3→4. 물리 I 진입 증거는 아님. |

24개 기계 판정: `runtime314-verdict.json`, 재계산 스크립트 `verify-runtime314.py`. 명령/수신 기록과 화면을 함께 사용했다. UI runner1개 성공과24개 동작 판정은 서로 다른 집계다.

## 보존과 반환

- 설치 전 정상313의 실제 Save 및 Home 저장에서 `포르쉐 바이브 최종`489원본자막/223클립/107669프레임/60000:1001fps 저장 성공. 화면505행은 무음 등을 포함한 표시 행이다.
- 설치 직후 프로젝트430파일과57/78큐91파일 모두 바이트·해시 일치.
- 최종 재열기 후 기존430파일 중428개 일치·누락0. 다른2개는 `waveform-source-peaks` 본체와 manifest이며 manifest의 byte_size/sha256만 변경됐다. 자막 문구·시간·클립·프로젝트 본체는 바이트 그대로이고57/78큐91파일도 동일하다. 별도 시험 프로젝트2개에60파일이 추가됐다. `preservation-final-classification.json`.
- AISS 실행 옵션 없이 정상 재실행한 뒤 실제 Home 카드에서 `포르쉐 바이브 최종`을 열었다. source489/표시505, 원본 영상 준비, F41015/107669·11:24 복원. runner 종료 후에도 같은 화면이 남아 있다. `restored-original-events314.json`, `after-runner-exit314.png`.

## 미입증·제외·후속 관측

- 합성키의 요청 F2는 HID58/F1, F3는 HID59/F2로 전달됐다. 실제 물리 F2/Shift+Enter/방향키 전체 조합을 사용자 Esc 확인으로 대신하지 않는다. 합성 Esc는 콜백0이었고 물리 Esc는 정상 수신/취소됐다.
- 초기 빠른 입력 중 GC 키보드 상태 전환, 구 컨테이너 경로를 사용한39631, 소프트 키보드에 가려진 프레임 숫자판39647–39648은 PASS에서 제외했다. 이때 입력은 시험 자막에만 들어갔다.
- 39659의 분할 텍스트 오른쪽 끝 탭은 x951/y513으로 반올림되어 컨트롤 오른쪽 경계에 닿았고, 영상 window gesture가 받으며 재생을 시작했다. 커서는 그대로였다. 실제 팝업 안쪽 터치도 충돌하는지와 가장자리 좌표 오차를 구분해야 한다. 끝 분할 PASS는 커서값을 확인한`>` 버튼 경로에 한정한다. `split-touch-observation314.json`.
- 소프트 키보드 회전, 물리 I 진입, 전체 컷/VAD 성능·정확도, STT2/빈 구간·전체 자막 품질은 열려 있다. TestFlight 작업은 수행하지 않았다.
- 기기 native 영상 녹화는 capability 미지원이었다. 동작 화면 시퀀스·실제 값·수신 로그를 보존했으며 영상 녹화 성공으로 보고하지 않는다.
