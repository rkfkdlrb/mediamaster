import AppKit

enum EditorStyle {
    static let font = NSFont.systemFont(ofSize: 14)
    static let lineSpacing: CGFloat = 4
}

/// 줄 간격을 글자 속성이 아니라 레이아웃 단계에서 넣는다.
/// 직접 친 글, 붙여넣은 글, 불러온 글 모두 줄 간격이 똑같이 나온다.
final class LineSpacer: NSObject, NSLayoutManagerDelegate {
    static let shared = LineSpacer()

    func layoutManager(_ layoutManager: NSLayoutManager, lineSpacingAfterGlyphAt glyphIndex: Int,
                       withProposedLineFragmentRect rect: NSRect) -> CGFloat {
        EditorStyle.lineSpacing
    }
}

/// 편집 창: 위에는 글 쓰는 영역, 아래에는 한 줄짜리 정보 표시.
final class EditorWindowController: NSWindowController, NSWindowDelegate, NSTextViewDelegate {
    private let textView: NSTextView
    private let countLabel = NSTextField(labelWithString: "")
    private let formatLabel = NSTextField(labelWithString: "")

    private var characterCount = 0
    private var lineCount = 1

    private static let numberFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter
    }()

    init() {
        let scrollView = NSTextView.scrollableTextView()
        guard let editor = scrollView.documentView as? NSTextView else {
            fatalError("텍스트 뷰를 만들 수 없습니다")
        }
        textView = editor

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 480),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false)
        super.init(window: window)

        // 색은 전부 시스템 색을 써서 라이트/다크 모드를 자동으로 따라간다.
        window.delegate = self
        window.minSize = NSSize(width: 320, height: 220)
        window.titlebarAppearsTransparent = true
        window.backgroundColor = .textBackgroundColor
        window.isRestorable = true

        configureTextView()

        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = .textBackgroundColor
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false

        let small = NSFont.systemFont(ofSize: 11)
        for label in [countLabel, formatLabel] {
            label.font = small
            label.textColor = .secondaryLabelColor
            label.lineBreakMode = .byTruncatingTail
            label.translatesAutoresizingMaskIntoConstraints = false
        }
        formatLabel.alignment = .right
        formatLabel.toolTip = "저장 형식 (글자 인코딩 · 줄바꿈 방식)"
        countLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        formatLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        formatLabel.setContentHuggingPriority(.defaultHigh, for: .horizontal)

        let content = NSView(frame: NSRect(x: 0, y: 0, width: 640, height: 480))
        content.addSubview(scrollView)
        content.addSubview(separator)
        content.addSubview(countLabel)
        content.addSubview(formatLabel)

        let barHeight: CGFloat = 26
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: content.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: separator.topAnchor),

            separator.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            separator.heightAnchor.constraint(equalToConstant: 1),
            separator.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -barHeight),

            countLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            countLabel.centerYAnchor.constraint(equalTo: content.bottomAnchor, constant: -barHeight / 2),

            formatLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            formatLabel.centerYAnchor.constraint(equalTo: countLabel.centerYAnchor),
            formatLabel.leadingAnchor.constraint(greaterThanOrEqualTo: countLabel.trailingAnchor, constant: 12),
        ])
        window.contentView = content

        window.center()
        windowFrameAutosaveName = "MemoEditorWindow"
        window.makeFirstResponder(textView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:)는 쓰지 않습니다")
    }

    private func configureTextView() {
        textView.delegate = self

        // 순수 텍스트 전용: 서식·그림·글꼴 변경 없음
        textView.isRichText = false
        textView.importsGraphics = false
        textView.usesFontPanel = false
        textView.usesRuler = false
        textView.allowsUndo = true

        // 입력한 글자가 몰래 바뀌지 않도록 자동 치환은 모두 끈다.
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false

        // 찾기 막대 (⌘F)
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true

        // 자동 줄바꿈은 항상 켜짐: 글 영역 너비에 맞춰 줄이 넘어간다.
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.textContainer?.widthTracksTextView = true

        textView.textContainerInset = NSSize(width: 12, height: 14)
        textView.layoutManager?.delegate = LineSpacer.shared
        textView.font = EditorStyle.font
        textView.textColor = .textColor
        textView.backgroundColor = .textBackgroundColor
        textView.insertionPointColor = .controlAccentColor
    }

    // MARK: 문서와 주고받기

    var currentText: String { textView.string }

    func show(text: String, formatLabel label: String) {
        textView.string = text
        textView.font = EditorStyle.font
        textView.textColor = .textColor
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
        (document as? NSDocument)?.undoManager?.removeAllActions()
        formatLabel.stringValue = label
        recount()
        refreshStatus()
    }

    func setFormatLabel(_ label: String) {
        formatLabel.stringValue = label
    }

    // MARK: 하단 정보 표시

    private func recount() {
        var total = 0
        var breaks = 0
        for character in textView.string {
            total += 1
            if character.isNewline { breaks += 1 }
        }
        characterCount = total - breaks
        lineCount = breaks + 1
    }

    private func refreshStatus() {
        let whole = textView.string as NSString
        var selected = 0
        for value in textView.selectedRanges {
            let range = value.rangeValue
            guard range.length > 0, NSMaxRange(range) <= whole.length else { continue }
            for character in whole.substring(with: range) where !character.isNewline {
                selected += 1
            }
        }
        var status = "\(Self.format(characterCount))자 · \(Self.format(lineCount))줄"
        if selected > 0 { status += "   (\(Self.format(selected))자 선택)" }
        countLabel.stringValue = status
    }

    private static func format(_ number: Int) -> String {
        numberFormatter.string(from: NSNumber(value: number)) ?? String(number)
    }

    // MARK: NSTextViewDelegate

    func textDidChange(_ notification: Notification) {
        recount()
        refreshStatus()
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        refreshStatus()
    }

    func undoManager(for view: NSTextView) -> UndoManager? {
        (document as? NSDocument)?.undoManager
    }

    // MARK: NSWindowDelegate

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? {
        (document as? NSDocument)?.undoManager
    }
}
