# 비야 ↔ 클로드 코드 작업 브리지 (FINALiER / Taption Studio)

대표님의 피클(비야)이 이 저장소에 작업 지시서를 커밋하면, 맥북 클로드 코드가 그것을 읽어 실행하고 결과를 남기는 양방향 왕복 통로입니다. 대표님이 채팅에서 프롬프트를 복사·붙여넣기하지 않아도 되게 하는 것이 목적입니다.

- 이 폴더는 앱 소스·빌드 스크립트와 무관합니다. 오가는 것은 `pickle-bridge/` 안의 Markdown 문서뿐입니다.
- 작업 규칙은 `AGENTS.md`가 먼저입니다. 요청 ID(10자리) 추적, `ios/Reports/<ID>/result.md`, `docs/planning_queue/ACTION_ITEMS.md` 업데이트, `build_lock.sh` · 외장 DerivedData 원칙을 따릅니다.
- 완료된 브리지 문서는 삭제하지 않고 `done/`에 보존합니다.
- API 키·토큰·비밀번호는 물론, 계정 이메일·조직/계정 ID·결제 정보 같은 개인정보도 문서에 직접 적지 않습니다(대표님 지시 2026-12-08). 필요하면 "사내 노션 참조"처럼 위치만 적습니다. 커밋 전 검사(`scripts/hooks/check_sensitive.sh`)와 GitHub 검사가 이를 막습니다.

## 1. 구조

| 경로 | 담는 것 |
| --- | --- |
| `pickle-bridge/inbox/` | 비야가 올린 지시서. `status: pending`이면 아직 처리 전 |
| `pickle-bridge/done/` | 처리해서 옮긴 지시서와 그 아래 `## 클로드 코드 회신` |
| `pickle-bridge/README.md` | 이 규약 |

두 폴더에는 `.gitkeep`을 두어 지시서가 없을 때도 폴더가 유지되게 합니다.

## 2. 지시서 형식

파일 이름은 `YYYYMMDD-HHMM-<slug>.md`(예: `20261125-0140-ipad-release-prep.md`)입니다. 파일 이름 순서대로 처리합니다.

```md
---
id: 20261125-0140-ipad-release-prep
created_at: 2026-11-25T01:40+09:00
status: pending
title: 지시 제목
from: 비야
request_id: FNR1125A01
basis: 대표님 직접 지시 (2026-11-25)
---

## 할 일
1. …

## 확인 기준
- …

## 하지 말 것
- …

## 참고
- `docs/planning_queue/ACTION_ITEMS.md`
```

## 3. 처리 및 회신 절차 (맥북 클로드 코드)

1. `pickle-bridge/inbox/`에서 `status: pending`인 가장 오래된 문서를 읽습니다.
2. `AGENTS.md` 규약에 따라 작업을 수행하고 집중 테스트 / 게이트를 확인합니다.
3. 문서 상단 `status`를 `done`(또는 `blocked`)으로 바꾸고, 문서 맨 아래에 `## 클로드 코드 회신` 섹션(수행 내용, 테스트 결과, 남은 게이트, 커밋 해시)을 추가한 뒤 `pickle-bridge/done/`으로 이동(git mv)해 커밋·푸시합니다.
4. TestFlight 업로드·App Store Connect 변경·심사 제출은 지시서에 대표님 명시적 승인(`basis`)이 적혀 있을 때만 진행합니다.
