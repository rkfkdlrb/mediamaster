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

run_once light -AppleInterfaceStyle Light || exit 1
run_once dark -AppleInterfaceStyle Dark || exit 1
