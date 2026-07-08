DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T171227Z-cpd
TIMESTAMP=2026-07-06T17:16:39Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T171227Z-cpd.json

역할: 크피디
범위: CapCut/OpenCut public repo applicability review for Taption ACTION_ITEMS retry

읽은 파일:
- AGENTS.md (§106 clean-room 원칙, §107-112 external-source boundary, Group 정의)
- docs/agent_communication/cooperation.md (handoff contract, hard boundaries)
- docs/planning_queue/ACTION_ITEMS.md (Group A/B/C/D/E/F, live order 1–15, owner files, validation gates)
- 공개 GitHub landing/README 12건 (WebFetch로 조회, 아래 findings에 repo별 위치 명시)

결론:
- 12개 후보 중 Taption ACTION_ITEMS에 붙일 만한 **clean-room 개념**은 사실상 두 갈래로만 수렴한다: (1) Group E 멀티클립 데이터모델 형태(track→segment→material + source/target timerange), (2) Group C silence/중복테이크 휴리스틱. 나머지는 대부분 **CapCut/JianYing 독점(현재 암호화된) draft 포맷** 리버스엔지니어링이라 포맷 채택 자체가 제품/법무 리스크다.
- **Group D(project-open/photos)에 적용할 후보는 0건**이다. 어떤 repo도 mobile Photos 라이브러리 복원/progressive project-open을 다루지 않는다.
- 코드/스크립트 반입 대상은 **없음**. AGENTS.md §106에 따라 추상 개념(데이터모델 shape, threshold 아이디어)만 참고하고, 파일 포맷 호환을 목표로 삼지 말 것을 강하게 권고한다.
- Taption 자체 ACTION_ITEMS(TimelineSnapshot/retained CALayer/single RenderClock 설계)가 이 web/desktop repo들보다 이미 더 구체적이다. 특히 Group A(120Hz retained/Metal)에 native iOS 관점을 주는 repo는 하나도 없다.

findings:

1) repo별 확인 위치 + 2) 적용 후보 + 3) 붙일 그룹
- **GuanYixuan/pyJianYingDraft** (README, Apache-2.0): tracks / segments / materials 3계층 분리, `source_timerange`+`target_timerange`, 내부 microsecond 단위, `relative_index` 레이어링. → **Group E** 멀티클립 데이터모델 형태의 clean-room 확인용(=Taption `TimelineSnapshot`의 material/segment 분리, source-space/timeline-space invariant 검증). **개념만**, 포맷 아님.
- **openvideodev/react-video-editor** (README, dual-license/상용): PixiJS v8 retained scene-graph + WebCodecs GPU 렌더, `@openvideo/timeline`/`@openvideo/core` 분리, Zustand state. → **Group A** "immutable timeline state ↔ retained/GPU 렌더 분리" 개념 확인용. 단 web-GPU라 CALayer/Metal로 직접 이식 불가, **코드 반입 금지(상용 라이선스)**.
- **mrbuslov/capcut-ai-editor → SmartCut** (README, MIT): 자막 세그먼트 사이 gap>1s를 silence로 보고 자동 제거 + 중복 테이크(반복 발화) collapse. → **Group C**. subtitle-gap 기반 silence threshold + (신규 아이디어) duplicate-take collapse. 단 Taption Group C의 authority는 **visual scene-cut**이므로 이건 audio/자막-gap 보조축(=manual-VAD/silence 쪽)에만 붙임.
- **renezander030/capcut-cli** (README, MIT): "JSON in/JSON out", version-aware schema validation, atomic edit + 원본 backup. → **validation harness** 개념(project save/autosave round-trip + schema-version 검증 게이트). 포맷은 CapCut 독점이므로 패턴만.
- **emosheeep/capcut-export** (README, MIT, **EOL**): FFmpeg stream-copy 클립 추출, `--offset` 기본 2s로 keyframe-seek 부정확성 보정. → **Group E/C proof note**: keyframe-seek vs exact-frame 드리프트 gotcha(Taption의 source-fps frame-exact 요구, non-30fps proof와 정합). EOL 사유(2024 CapCut draft 암호화)가 곧 포맷 리스크 증거.
- **barashik07/capsrt** (README, MIT): draft_content.json에서 subtitle/text material → SRT 단방향 추출, timing 보존, client-side. → 낮은 적용성. SRT 자체는 open format이라 Taption은 이미 보유. 개념 신규성 없음.
- **Hommy-master/capcut-mate** (README, Apache-2.0): FastAPI draft 생성, materials/tracks/segments microsecond, 자막 keyword-highlight 스타일. → pyJianYingDraft와 동일 데이터모델(중복). cloud-render 지향이라 적용성 더 낮음.
- **GuanYixuan/pyCapCut** (README, **라이선스 미표기**): pyJianYingDraft의 CapCut 이식판, 동일 3계층 모델. → pyJianYingDraft로 dedup, **라이선스 불명이라 제외**.
- **luoluoluo22/jianying-editor-skill** (README, MIT): voiceover 오디오 기준 frame-by-frame 자막 정렬, Windows JianYing 자동화. → Group C STT edge-forcing과 개념 겹치나 "desktop 앱 UI 자동화"라 알고리즘 이식 대상 아님. 낮은 적용성.
- **OpenCut-app/OpenCut** (README, MIT): CapCut 대안 web editor, 현재 ground-up rewrite 중이라 **timeline/render 아키텍처가 README에 없음**(저신뢰). Rust core 계획은 Taption native 경로와 무관.
- **msgbyte/cutia** (README, MIT): OpenCut fork, Next.js multi-track real-time preview. → OpenCut과 lineage 중복, 신규 정보 없음.

4) 중복/제외 사유:
- pyCapCut → pyJianYingDraft로 dedup(Apache-2.0 원본 선호) + 라이선스 미표기 제외.
- cutia → OpenCut fork로 dedup.
- capcut-mate → pyJianYingDraft와 데이터모델 중복(server/cloud 지향이라 후순위).
- capsrt/OpenCut/cutia/jianying-editor-skill → 개념 신규성/이식성 부족으로 실질 제외(참고만).
- **Group D 전체 제외**: mobile Photos 복원/progressive open 다루는 repo 없음.
- **Group B(keyboard) 제외**: packet 범위 밖 + 해당 repo도 없음.

5) 라이선스/제품 리스크:
- **최상위 리스크(제품)**: pyJianYingDraft·pyCapCut·capcut-cli·capcut-mate·capcut-export·capsrt·jianying-editor-skill·SmartCut 8건 모두 **CapCut/JianYing 독점 포맷 리버스엔지니어링**이며, 2024년부터 CapCut Pro가 draft를 **암호화**(capcut-export EOL 사유)했다. → Taption이 CapCut/JianYing 파일 호환을 목표로 삼으면 ToS/법무 + 기술(암호화) + 경쟁사 종속 리스크. **포맷 호환 금지**, 추상 데이터모델 shape만 clean-room.
- **라이선스**: OpenCut/cutia/capcut-cli/capcut-export/capsrt/SmartCut/jianying-editor-skill = MIT(README 기준). pyJianYingDraft/capcut-mate = Apache-2.0. pyCapCut = **미표기(제외)**. react-video-editor = **dual-license 상용(>3인 조직 상용 필요) → 코드 반입 금지, 개념만**.
- AGENTS.md §106 상 MIT/Apache라도 **코드·스크립트·긴 프롬프트 직접 반입 금지**, 운영 원칙/개념 요약만 로컬 clean-room 반영.

6) proof boundary:
- 본 리뷰는 **각 repo의 public GitHub landing/README를 WebFetch(요약 모델 렌더)** 로 조회한 결과다. LICENSE 파일 원문·소스 트리 line-by-line·clone/build는 **하지 않았다**.
- 라이선스 문자열은 README 보고값이며 LICENSE 파일 대조 미검증. pyCapCut 라이선스 확인 불가.
- OpenCut timeline/render 아키텍처는 rewrite 진행중이라 README에 없음 → 해당 항목 **저신뢰**.
- 이건 applicability triage이지 code audit이 아니다. 직접 파일 수정·repo 반입 없음, dirty worktree 보존, app 문구 변경 없음.

7) 추천 분배 lane:
- **크PD(본 handoff)**: read-only 개념 추출 + 라이선스/포맷 리스크 게이트(완료). 후속으로 요청 시 단일 repo 심층 개념 리뷰 가능.
- **보조1**: Group E data-model 패리티 노트 — pyJianYingDraft(Apache-2.0) 추상 track/segment/material + dual-timerange shape를 Taption `TimelineSnapshot`/source-space invariant와 대조. **포맷 채택 아님** 명시.
- **보조2**: Group C spike — subtitle-gap silence threshold + hysteresis + (future) duplicate-take collapse 아이디어를 SmartCut 개념 기반으로 정리하되 **visual scene-cut authority와 분리**, audio 보조축으로만.
- **보조3**: validation-harness 아이디어 — capcut-cli(schema-version round-trip + atomic/backup) + capcut-export(keyframe-seek vs exact-frame drift) 개념을 Taption NLE compatibility report/non-30fps frame-semantics proof 게이트로 흡수.
- **덱스**: 어떤 개념이 implementation brief로 승격될지 최종 판정, 그리고 "CapCut/JianYing 포맷 호환 비목표" 제품 경계 owner.

덱스 확인 포인트:
- Group D는 이번 후보군에서 적용 대상 0건임을 확인하고, photos/project-open은 외부 repo가 아닌 Taption 내부 경로로만 진행할지 결정.
- pyJianYingDraft 데이터모델 개념을 Group E 보조1에 붙일지 vs Taption 기존 TimelineSnapshot 설계로 충분하다고 보고 보류할지 판정.
- SmartCut의 duplicate-take collapse는 현재 ACTION_ITEMS에 없는 신규 아이디어 — Group C 후속 backlog로 등록할지 대표님 intake 필요 여부 판단.
- 제품 경계 확정: "CapCut/JianYing draft 파일 호환"을 Group E 목표에서 명시적으로 제외(LumaFusion/VLLO 시도와 달리 CapCut은 암호화+경쟁사 종속)로 문서화할지.
- 라이선스: react-video-editor(dual 상용), pyCapCut(미표기)는 참고 금지 목록으로 못박을지.
