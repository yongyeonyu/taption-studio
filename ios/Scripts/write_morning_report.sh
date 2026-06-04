#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPORT_DIR="$ROOT_DIR/Reports/Morning"
SNAPSHOT_PATH="$ROOT_DIR/Reports/Snapshots/latest.png"
APP_SNAPSHOT_PATH="$ROOT_DIR/Reports/Snapshots/latest_app.png"
REPORT_PATH="$REPORT_DIR/latest.md"

mkdir -p "$REPORT_DIR"

{
  echo "# 아침 보고서"
  echo
  echo "## 요약"
  echo "- 작업: ${WORK_SUMMARY:-미입력}"
  echo "- 결과: ${WORK_RESULT:-미입력}"
  echo "- 대표님 확인 필요: ${NEEDS_REVIEW:-미입력}"
  echo
  echo "## 검증"
  echo "- 빌드: ${BUILD_STATUS:-미입력}"
  echo "- 테스트: ${TEST_STATUS:-미입력}"
  if [[ -f "$SNAPSHOT_PATH" ]]; then
    echo "- 스냅샷: $SNAPSHOT_PATH"
  else
    echo "- 스냅샷: 없음"
  fi
  if [[ -f "$APP_SNAPSHOT_PATH" ]]; then
    echo "- 앱 중심 스냅샷: $APP_SNAPSHOT_PATH"
  fi
  echo "- 로컬 fixture: ${FIXTURE_STATUS:-미입력}"
  echo "- 실기기 설치: ${DEVICE_STATUS:-미입력}"
  echo "- Help 갱신: ${HELP_STATUS:-미입력}"
  echo "- 광고/유료 영향: ${MONETIZATION_STATUS:-미입력}"
  echo
  echo "## 다음 추천 작업 1개"
  echo "- ${NEXT_TASK:-미입력}"
} > "$REPORT_PATH"

echo "Morning report saved: $REPORT_PATH"
