# Memo

Apple Silicon용 순수 텍스트 메모장.

- 서식 없는 순수 텍스트만 다룹니다 (자동 줄바꿈 항상 켜짐)
- 새 메모는 UTF-8 + Windows 줄바꿈(CRLF)으로 저장되어 Windows 메모장에서 그대로 열립니다
- 기존 파일은 원래의 인코딩과 줄바꿈 방식을 유지합니다 (UTF-8, UTF-16, 예전 한글 Windows의 CP949)
- 하단에 글자 수 · 줄 수 · 저장 형식 표시, 인쇄 지원
- 시스템 라이트/다크 모드를 자동으로 따라갑니다

## 빌드

Xcode 명령어 도구가 설치된 Apple Silicon Mac에서:

    ./build.sh

결과물은 `build/Memo.app` 입니다.
