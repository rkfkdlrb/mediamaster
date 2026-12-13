import Foundation

// TextCodec(인코딩·줄바꿈 처리) 자동 점검. 실패가 하나라도 있으면 종료 코드 1.
var failures = 0
func check(_ ok: Bool, _ name: String) {
    print(ok ? "ok   - \(name)" : "FAIL - \(name)")
    if !ok { failures += 1 }
}
func bytes(_ s: String) -> [UInt8] { Array(s.utf8) }

// 1. 새 문서: UTF-8(BOM 없음) + CRLF
do {
    let out = TextCodec.encode("가나다\n둘째 줄\n", format: TextFormat())
    check(Array(out.data) == bytes("가나다\r\n둘째 줄\r\n"), "새 문서는 UTF-8 + CRLF로 저장")
    check(out.format.encoding == .utf8 && !out.format.hasBOM, "새 문서는 BOM 없음")
}

// 2. Windows 파일(CRLF)을 열었다 저장하면 바이트가 그대로
do {
    let original = Data(bytes("첫 줄\r\n둘째 줄\r\n\r\n끝"))
    let doc = TextCodec.decode(original)
    check(doc.text == "첫 줄\n둘째 줄\n\n끝", "CRLF 파일은 편집 중 \\n 으로 통일")
    check(doc.format.lineEnding == .crlf && doc.format.encoding == .utf8, "CRLF · UTF-8 인식")
    check(TextCodec.encode(doc.text, format: doc.format).data == original, "CRLF 파일 왕복 시 바이트 동일")
}

// 3. Mac/Linux 파일(LF)은 LF 그대로 유지
do {
    let original = Data(bytes("alpha\nbeta\ngamma\n"))
    let doc = TextCodec.decode(original)
    check(doc.format.lineEnding == .lf, "LF 인식")
    check(TextCodec.encode(doc.text, format: doc.format).data == original, "LF 파일 왕복 시 바이트 동일")
}

// 4. UTF-8 BOM 유지
do {
    let original = Data([0xEF, 0xBB, 0xBF] + bytes("한글\r\n메모"))
    let doc = TextCodec.decode(original)
    check(doc.text == "한글\n메모" && doc.format.hasBOM, "UTF-8 BOM 인식 (본문에 BOM 안 섞임)")
    check(TextCodec.encode(doc.text, format: doc.format).data == original, "UTF-8 BOM 파일 왕복 시 바이트 동일")
}

// 5. 예전 한글 Windows 메모장 파일(CP949)
do {
    let original = Data([0xC7, 0xD1, 0xB1, 0xDB, 0x0D, 0x0A, 0x41])   // "한글\r\nA"
    let doc = TextCodec.decode(original)
    check(doc.text == "한글\nA", "CP949 한글 파일이 깨지지 않고 열림")
    check(doc.format.encoding == TextCodec.cp949, "CP949 인식")
    check(TextCodec.encode(doc.text, format: doc.format).data == original, "CP949 파일 왕복 시 바이트 동일")
    // CP949로 담을 수 없는 글자를 넣으면 UTF-8로 바꿔 저장
    let upgraded = TextCodec.encode(doc.text + "🙂", format: doc.format)
    check(upgraded.format.encoding == .utf8, "CP949에 없는 글자는 UTF-8로 전환")
    check(Array(upgraded.data) == bytes("한글\r\nA🙂"), "전환 후에도 내용·줄바꿈 유지")
}

// 6. UTF-16 LE (Windows 메모장의 '유니코드' 저장)
do {
    var original = Data([0xFF, 0xFE])
    original.append("메모\r\nmemo".data(using: .utf16LittleEndian)!)
    let doc = TextCodec.decode(original)
    check(doc.text == "메모\nmemo" && doc.format.encoding == .utf16LittleEndian, "UTF-16 LE BOM 인식")
    check(TextCodec.encode(doc.text, format: doc.format).data == original, "UTF-16 LE 파일 왕복 시 바이트 동일")
}

// 7. BOM 없는 UTF-16 LE
do {
    let original = "plain ascii text\r\nsecond line".data(using: .utf16LittleEndian)!
    let doc = TextCodec.decode(original)
    check(doc.text == "plain ascii text\nsecond line", "BOM 없는 UTF-16 LE 추정")
    check(TextCodec.encode(doc.text, format: doc.format).data == original, "BOM 없는 UTF-16 왕복 시 바이트 동일")
}

// 8. 붙여넣기로 섞여 들어온 줄바꿈도 저장할 때 하나로 통일
do {
    let out = TextCodec.encode("a\r\nb\rc\nd", format: TextFormat())
    check(Array(out.data) == bytes("a\r\nb\r\nc\r\nd"), "섞인 줄바꿈을 CRLF로 통일")
}

// 9. 빈 파일, 줄바꿈 없는 파일
do {
    let empty = TextCodec.decode(Data())
    check(empty.text.isEmpty && empty.format == TextFormat(), "빈 파일은 새 문서와 같은 형식")
    check(TextCodec.encode("", format: empty.format).data.isEmpty, "빈 문서는 0바이트로 저장")
    let oneLine = TextCodec.decode(Data(bytes("한 줄짜리")))
    check(oneLine.format.lineEnding == .crlf, "줄바꿈 없는 파일은 CRLF 기본")
}

print(failures == 0 ? "\n모든 점검 통과" : "\n실패 \(failures)건")
exit(failures == 0 ? 0 : 1)
