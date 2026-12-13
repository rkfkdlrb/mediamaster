import Foundation

/// 줄바꿈 방식. 편집 중에는 항상 "\n" 하나로 다루고, 저장할 때만 바꿔 쓴다.
enum LineEnding: String {
    case crlf = "\r\n"   // Windows
    case lf = "\n"       // macOS / Linux
    case cr = "\r"       // 아주 오래된 Mac

    var label: String {
        switch self {
        case .crlf: return "CRLF"
        case .lf: return "LF"
        case .cr: return "CR"
        }
    }
}

/// 파일이 디스크에 저장되는 형식.
/// 새 문서의 기본값은 Windows 메모장에서 바로 열리는 UTF-8(BOM 없음) + CRLF.
struct TextFormat: Equatable {
    var encoding: String.Encoding = .utf8
    var hasBOM: Bool = false
    var lineEnding: LineEnding = .crlf

    var encodingLabel: String {
        switch encoding {
        case .utf8: return hasBOM ? "UTF-8 BOM" : "UTF-8"
        case .utf16LittleEndian: return "UTF-16 LE"
        case .utf16BigEndian: return "UTF-16 BE"
        case .utf32LittleEndian: return "UTF-32 LE"
        case .utf32BigEndian: return "UTF-32 BE"
        case TextCodec.cp949: return "CP949"
        case .isoLatin1: return "Latin-1"
        default: return "기타"
        }
    }

    var label: String { "\(encodingLabel) · \(lineEnding.label)" }
}

enum TextCodec {
    /// 예전 한글 Windows 메모장의 "ANSI" 저장 형식 (EUC-KR 확장).
    static let cp949 = String.Encoding(
        rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.dosKorean.rawValue)))

    // MARK: 읽기

    static func decode(_ data: Data) -> (text: String, format: TextFormat) {
        var format = TextFormat()
        var raw: String?

        // 1) BOM이 있으면 그대로 따른다.
        let head = [UInt8](data.prefix(4))
        let boms: [([UInt8], String.Encoding)] = [
            ([0xEF, 0xBB, 0xBF], .utf8),
            ([0xFF, 0xFE, 0x00, 0x00], .utf32LittleEndian),
            ([0x00, 0x00, 0xFE, 0xFF], .utf32BigEndian),
            ([0xFF, 0xFE], .utf16LittleEndian),
            ([0xFE, 0xFF], .utf16BigEndian),
        ]
        for (bom, enc) in boms where head.starts(with: bom) {
            if let s = String(data: Data(data.dropFirst(bom.count)), encoding: enc) {
                raw = s
                format.encoding = enc
                format.hasBOM = true
            }
            break
        }

        // 2) BOM 없는 UTF-16 (영문 위주 파일은 한 바이트 걸러 0이 나온다).
        if raw == nil, let enc = guessUTF16(data), let s = String(data: data, encoding: enc) {
            raw = s
            format.encoding = enc
            format.hasBOM = false
        }

        // 3) UTF-8 → 4) 한글 Windows(CP949) → 5) 무엇이든 읽히는 Latin-1.
        if raw == nil {
            for enc in [String.Encoding.utf8, cp949, .isoLatin1] {
                if let s = String(data: data, encoding: enc) {
                    raw = s
                    format.encoding = enc
                    format.hasBOM = false
                    break
                }
            }
        }

        let text = raw ?? String(decoding: data, as: UTF8.self)
        // 줄바꿈이 하나도 없는 파일은 새 문서처럼 CRLF로 저장한다.
        format.lineEnding = detectLineEnding(text) ?? .crlf
        return (normalize(text), format)
    }

    // MARK: 쓰기

    /// 글자를 원래 인코딩으로 담을 수 없으면(예: CP949 파일에 이모지 입력) UTF-8로 바꿔 저장한다.
    static func encode(_ text: String, format: TextFormat) -> (data: Data, format: TextFormat) {
        var used = format
        var body = normalize(text)
        if used.lineEnding != .lf {
            body = body.replacingOccurrences(of: "\n", with: used.lineEnding.rawValue)
        }

        var payload = body.data(using: used.encoding, allowLossyConversion: false)
        if payload == nil {
            used.encoding = .utf8
            used.hasBOM = false
            payload = Data(body.utf8)
        }

        var out = Data()
        if used.hasBOM { out.append(contentsOf: bomBytes(for: used.encoding)) }
        out.append(payload ?? Data())
        return (out, used)
    }

    // MARK: 줄바꿈

    /// 모든 줄바꿈을 "\n" 하나로 통일한다.
    static func normalize(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: { $0.value == 0x0D }) else { return text }
        return text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    /// 가장 많이 쓰인 줄바꿈 방식. 줄바꿈이 없으면 nil.
    static func detectLineEnding(_ text: String) -> LineEnding? {
        var crlf = 0, lf = 0, cr = 0
        var pendingCR = false
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x0D:
                if pendingCR { cr += 1 }
                pendingCR = true
            case 0x0A:
                if pendingCR { crlf += 1 } else { lf += 1 }
                pendingCR = false
            default:
                if pendingCR { cr += 1 }
                pendingCR = false
            }
        }
        if pendingCR { cr += 1 }
        if crlf == 0 && lf == 0 && cr == 0 { return nil }
        if crlf >= lf && crlf >= cr { return .crlf }
        return lf >= cr ? .lf : .cr
    }

    // MARK: 내부

    private static func bomBytes(for encoding: String.Encoding) -> [UInt8] {
        switch encoding {
        case .utf8: return [0xEF, 0xBB, 0xBF]
        case .utf16LittleEndian: return [0xFF, 0xFE]
        case .utf16BigEndian: return [0xFE, 0xFF]
        case .utf32LittleEndian: return [0xFF, 0xFE, 0x00, 0x00]
        case .utf32BigEndian: return [0x00, 0x00, 0xFE, 0xFF]
        default: return []
        }
    }

    private static func guessUTF16(_ data: Data) -> String.Encoding? {
        guard data.count >= 4, data.count % 2 == 0 else { return nil }
        let sample = [UInt8](data.prefix(4096))
        var evenZeros = 0, oddZeros = 0
        for (i, byte) in sample.enumerated() where byte == 0 {
            if i % 2 == 0 { evenZeros += 1 } else { oddZeros += 1 }
        }
        let pairs = sample.count / 2
        if oddZeros * 10 >= pairs * 4 && evenZeros * 20 <= pairs { return .utf16LittleEndian }
        if evenZeros * 10 >= pairs * 4 && oddZeros * 20 <= pairs { return .utf16BigEndian }
        return nil
    }
}
