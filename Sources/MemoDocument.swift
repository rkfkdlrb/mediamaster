import AppKit

/// 순수 텍스트 문서 하나.
@objc(MemoDocument)
final class MemoDocument: NSDocument {
    static let plainTextType = "public.plain-text"

    private var text = ""
    private(set) var format = TextFormat()

    private var editor: EditorWindowController? {
        windowControllers.first as? EditorWindowController
    }

    // 어떤 확장자의 파일을 열어도 "순수 텍스트"로만 다룬다.
    override var fileType: String? {
        get { Self.plainTextType }
        set { }
    }

    override class var autosavesInPlace: Bool { true }

    override class func isNativeType(_ type: String) -> Bool { true }

    override class var writableTypes: [String] { [plainTextType] }

    override func writableTypes(for saveOperation: NSDocument.SaveOperationType) -> [String] {
        [Self.plainTextType]
    }

    // MARK: 창

    override func makeWindowControllers() {
        let controller = EditorWindowController()
        addWindowController(controller)
        controller.show(text: text, formatLabel: format.label)
    }

    // MARK: 읽기 / 쓰기

    override func read(from data: Data, ofType typeName: String) throws {
        let decoded = TextCodec.decode(data)
        text = decoded.text
        format = decoded.format
        // "저장된 내용으로 되돌리기"처럼 창이 이미 떠 있는 경우
        editor?.show(text: text, formatLabel: format.label)
    }

    override func data(ofType typeName: String) throws -> Data {
        if let editor = editor { text = editor.currentText }
        let encoded = TextCodec.encode(text, format: format)
        if encoded.format != format {
            format = encoded.format
            editor?.setFormatLabel(format.label)
        }
        return encoded.data
    }

    // MARK: 저장 창

    override func prepareSavePanel(_ savePanel: NSSavePanel) -> Bool {
        savePanel.isExtensionHidden = false      // .txt 확장자를 항상 보이게
        savePanel.allowsOtherFileTypes = true    // .md, .log 같은 이름도 허용
        return true
    }

    // MARK: 인쇄

    override func printOperation(withSettings printSettings: [NSPrintInfo.AttributeKey: Any]) throws -> NSPrintOperation {
        let info = (printInfo.copy() as? NSPrintInfo) ?? NSPrintInfo()
        for (key, value) in printSettings {
            info.dictionary().setObject(value, forKey: key.rawValue as NSString)
        }
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.leftMargin = 56
        info.rightMargin = 56
        info.topMargin = 56
        info.bottomMargin = 56

        let width = max(200, info.paperSize.width - info.leftMargin - info.rightMargin)
        let tall = CGFloat.greatestFiniteMagnitude

        // 화면이 다크 모드여도 종이에는 항상 흰 바탕에 검은 글씨로 찍는다.
        let page = NSTextView(usingTextLayoutManager: false)
        page.frame = NSRect(x: 0, y: 0, width: width, height: 10)
        page.appearance = NSAppearance(named: .aqua)
        page.isRichText = false
        page.drawsBackground = false
        page.minSize = NSSize(width: width, height: 10)
        page.maxSize = NSSize(width: width, height: tall)
        page.isVerticallyResizable = true
        page.isHorizontallyResizable = false
        page.textContainerInset = .zero
        page.textContainer?.lineFragmentPadding = 0
        page.textContainer?.size = NSSize(width: width, height: tall)
        page.textContainer?.widthTracksTextView = true
        page.defaultParagraphStyle = EditorStyle.paragraphStyle
        page.font = NSFont.systemFont(ofSize: 11)
        page.textColor = .black
        page.string = editor?.currentText ?? text
        if let layout = page.layoutManager, let container = page.textContainer {
            layout.ensureLayout(for: container)
        }
        page.sizeToFit()

        let operation = NSPrintOperation(view: page, printInfo: info)
        operation.jobTitle = displayName
        return operation
    }
}
