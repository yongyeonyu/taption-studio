# Dex 셋업 프롬프트 (KPD script one-shot)

아래 블록을 Dex 세션에 전달한다.

---
KPD 통신은 repository-local script one-shot으로만 수행한다.

1. 현재 경로를 한 번 확인한다.

   `docs/agent_communication/scripts/dex_agent_status.sh`

2. 필요한 support 범위를 명시해 한 번 요청한다.

   `docs/agent_communication/scripts/cpd_delegate.sh --role 크피디 --scope "<bounded scope>" --request "<review/diagnosis/draft request>" [--file "<path>"]`

3. 명령이 출력한 KPD handoff 경로를 열고 최신 요청·버전·브랜치·검증 범위를
   확인한다.
4. KPD가 지정한 결과물을 다운로드한 뒤 Dex는 컴파일·테스트·실기기 검증을
   수행하고 PASS/FAIL, xcresult 실행 수와 원문 로그 경로를 회신한다.

금지:

- heartbeat automation, outbox poller, filesystem watcher, idle ping 생성
- `kpd_outbox.md`, `dex_outbox.md`, `kpd_heartbeat.md`, `dex_heartbeat.md`를
  현행 신호로 사용
- Dex가 KPD에 요청 범위 밖의 브랜치·머지·버전·main 변경 권한을 행사하지 않음

`--probe`는 실제 통신 장애 진단 시에만 명시적으로 한 번 실행한다.
---
