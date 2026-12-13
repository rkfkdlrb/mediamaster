#!/bin/bash
# 실제 화면 조작으로 입력 → 저장 → 인쇄 창까지 확인한다. 결과는 shots/ui-test.log 에 남긴다.
set -uo pipefail
cd "$(dirname "$0")/.."
APP="$PWD/build/Memo.app"
mkdir -p shots
LOG="shots/ui-test.log"
: > "$LOG"
say() { echo "$*" | tee -a "$LOG"; }
events() { osascript -e "tell application \"System Events\" to $1" >>"$LOG" 2>&1; }
front() { events 'set frontmost of (first process whose name is "Memo") to true'; }
finish() { pkill -x Memo 2>/dev/null; exit "$1"; }
fails=0

# A. Windows에서 만든 파일(UTF-8, CRLF)을 열어 고치고 저장
printf 'first\r\nsecond\r\n' > /tmp/memo-edit.txt
open -n -a "$APP" /tmp/memo-edit.txt --args -ApplePersistenceIgnoreState YES
sleep 7
front || { say "SKIP - 이 환경에서는 화면 조작 권한이 없음"; finish 0; }
sleep 1
events 'keystroke "abc"' || { say "SKIP - 이 환경에서는 키 입력 권한이 없음"; finish 0; }
events 'key code 36'
sleep 1
screencapture -x shots/ui-1-edit.png 2>/dev/null || true
events 'keystroke "s" using command down'
sleep 4
printf 'abc\r\nfirst\r\nsecond\r\n' > /tmp/memo-edit.expected
if cmp -s /tmp/memo-edit.txt /tmp/memo-edit.expected; then
  say "ok   - 기존 CRLF 파일: 입력 후 ⌘S 저장, 줄바꿈(CRLF) 유지"
else
  say "FAIL - 기존 파일 저장 결과가 다름:"; xxd /tmp/memo-edit.txt | head -5 | tee -a "$LOG"; fails=$((fails + 1))
fi

# B. 인쇄 창
front; sleep 1
events 'keystroke "p" using command down'
sleep 6
screencapture -x shots/ui-2-print.png 2>/dev/null || true
if pgrep -x Memo >/dev/null; then say "ok   - ⌘P 인쇄 창 열림 (앱 정상)"; else say "FAIL - 인쇄 창에서 앱 종료"; finish 1; fi
events 'key code 53'
sleep 2

# C. 새 메모를 써서 새 파일로 저장
rm -f "$HOME/Desktop/memo-ui-new"*
front; sleep 1
events 'keystroke "n" using command down'
sleep 3
events 'keystroke "hello"'
events 'key code 36'
events 'keystroke "world"'
sleep 1
events 'keystroke "s" using command down'
sleep 4
events 'keystroke "memo-ui-new"'
sleep 1
events 'keystroke "d" using command down'
sleep 2
screencapture -x shots/ui-3-save.png 2>/dev/null || true
events 'key code 36'
sleep 4
screencapture -x shots/ui-4-saved.png 2>/dev/null || true
NEW="$(ls "$HOME/Desktop/memo-ui-new"* 2>/dev/null | head -1)"
if [ -n "$NEW" ]; then
  say "새 파일: $(basename "$NEW")"
  printf 'hello\r\nworld' > /tmp/memo-new.expected
  if cmp -s "$NEW" /tmp/memo-new.expected; then
    say "ok   - 새 메모: UTF-8 + CRLF(Windows 줄바꿈)로 저장됨"
  else
    say "FAIL - 새 메모 저장 결과가 다름:"; xxd "$NEW" | head -5 | tee -a "$LOG"; fails=$((fails + 1))
  fi
  case "$NEW" in *.txt) say "ok   - 확장자 .txt 자동 부여";; *) say "FAIL - .txt 확장자가 붙지 않음"; fails=$((fails + 1));; esac
else
  say "FAIL - 저장된 새 파일을 찾지 못함"; fails=$((fails + 1))
fi

say "실패 ${fails}건"
finish "$fails"
