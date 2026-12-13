#!/bin/bash
# 빌드한 앱이 실제로 뜨는지 확인하고, 라이트/다크 모드 화면을 캡처한다.
set -uo pipefail
cd "$(dirname "$0")/.."
BIN="build/Memo.app/Contents/MacOS/Memo"
mkdir -p shots
printf '안녕하세요, Memo 입니다.\r\n윈도우 줄바꿈(CRLF)으로 저장된 파일입니다.\r\n\r\n자동 줄바꿈 확인용으로 일부러 길게 쓴 문장입니다. 창 너비를 넘어가면 가로 스크롤 없이 다음 줄로 자연스럽게 넘어가야 합니다. The quick brown fox jumps over the lazy dog.\r\n' > /tmp/memo-sample.txt

run_once() {   # $1 = 이름, 나머지 = 앱 인자
  local name="$1"; shift
  "$BIN" -ApplePersistenceIgnoreState YES "$@" /tmp/memo-sample.txt > "shots/$name.log" 2>&1 &
  local pid=$!
  sleep 8
  if ! kill -0 "$pid" 2>/dev/null; then
    echo "::error::앱이 실행 중에 종료되었습니다 ($name)"; cat "shots/$name.log"; return 1
  fi
  screencapture -x "shots/$name.png" 2>/dev/null || echo "화면 캡처 실패 ($name) — 실행 확인만 진행"
  kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
  echo "ok - $name 모드에서 실행 확인"
  return 0
}

# 1) 시스템이 라이트 모드일 때
defaults delete -g AppleInterfaceStyle 2>/dev/null || true
run_once light || exit 1

# 2) 시스템이 다크 모드일 때 (앱에는 아무 옵션도 주지 않는다)
defaults write -g AppleInterfaceStyle -string Dark
run_once dark || exit 1
defaults delete -g AppleInterfaceStyle 2>/dev/null || true

# 3) 앱이 켜져 있는 동안 시스템 모드를 바꿨을 때 (가능한 환경에서만)
"$BIN" -ApplePersistenceIgnoreState YES /tmp/memo-sample.txt > shots/live.log 2>&1 &
pid=$!
sleep 6
if osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true' 2>>shots/live.log; then
  sleep 5
  kill -0 "$pid" 2>/dev/null || { echo "::error::모드 전환 중 앱이 종료되었습니다"; exit 1; }
  screencapture -x shots/live-switch.png 2>/dev/null || true
  echo "ok - 실행 중 다크 모드 전환 확인"
  osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to false' 2>/dev/null || true
else
  echo "실행 중 전환 테스트는 이 환경에서 건너뜀"
fi
kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
exit 0
