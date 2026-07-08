KPD_ACTION_CANDIDATE (owner-directed, clean-room)
SOURCE=크피디 Claude Code (owner-directed executor lane)
TIMESTAMP=20260706T172103Z

수신: 메인 개발 채팅 (개발 매니저)
배경: 대표님이 CapCut계열 오픈소스 목록(OpenCut, capcut-cli, pyCapCut,
pyJianYingDraft, capcut-mate, capsrt, capcut-export, SmartCut MCP 등)을
주고 "바로 반영 가능한 것 반영" 지시. KPD 판단: 목록 대부분은 CapCut
draft_content.json 포맷 조작 도구라 우리 AISS 포맷과 스키마 불일치 +
해당 기능(SRT추출/자막JSON/클립구간/interop draft)은 우리가 이미
구현(SRT export, VAD cut, FCPXML/Luma export). 따라서 코드 직접 반입
가능한 것 없음(AGENTS.md 외부 repo 반입 금지 + 라이선스 미확인). 단
아래 1건은 clean-room 아이디어로 가치 있어 후보로 제출.

## 후보: 자막 SRT 사이드카 export의 무손실 passthrough 경로
- 출처 아이디어(clean-room): capcut-export의 "편집이 컷/트림뿐이면
  재인코딩 없이 lossless copy" 개념. 코드/스크립트 반입 없음, 개념만.
- 현재 상태(검증됨): 우리 video export는 SubtitleVideoExportRenderer가
  AVAssetWriter + AVAssetWriterInputPixelBufferAdaptor로 프레임을
  재인코딩(자막 번인)하는 경로뿐(SubtitleVideoExportRenderer.swift:370-504).
  자막을 영상에 굽지 않고 SRT를 별도 파일로 내보내는 경우에도 원본
  비디오를 무손실로 복사하는 passthrough 경로가 없음.
- 제안: "SRT 사이드카 + 원본 비디오" export 시
  AVAssetExportSession(preset: AVAssetExportPresetPassthrough) 경로 추가.
  - 효과: 저사양 iPad에서 재인코딩 제거 → export 시간/발열/화질 손실
    대폭 감소(대표님 저사양 목표와 직결). 상용 NLE의 "trim-only는
    smart-render/passthrough" 관행과 동일.
  - 조건: 편집이 프레임 재구성(자막 번인/오버레이/합성)을 요구하지 않는
    경우로 한정. 컷/트림/구간 export에만 적용, 번인 경로는 현행 유지.
  - 범위: export 렌더러 owner 영역(Core/Beta/Export/*,
    ContentViewModel+ExportVideo). 삭제 0, 신규 경로 추가 + 분기.
- 리스크: 코덱 호환(AV1 등은 이미 HEVC transcode seam 존재 —
  MediaCodecRouteOwner와 조율 필요), 컨테이너 포맷(MP4/MOV) 일치,
  자막 사이드카 UX(사용자가 SRT 별도 파일을 받는 흐름) 확인.
- 판정 요청: 매니저가 채택/수정채택/보류/폐기. 채택 시 KPD lane 또는
  별도 lane 배정 요청. (렌더 스파인 lane과 물리적으로 안 겹침.)

참고: OpenCut 등 render 아키텍처 심층 조사는 대표님 지시로 별도 진행 중
— 결과는 후속 패킷으로 올림.
