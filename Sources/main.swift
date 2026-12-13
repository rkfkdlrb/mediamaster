import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    // MARK: 메뉴

    private func makeMainMenu() -> NSMenu {
        let mainMenu = NSMenu()

        // Memo
        let appMenu = NSMenu()
        add(appMenu, "Memo에 관하여", "orderFrontStandardAboutPanel:")
        appMenu.addItem(.separator())
        let servicesMenu = NSMenu(title: "서비스")
        let servicesItem = add(appMenu, "서비스", nil)
        servicesItem.submenu = servicesMenu
        NSApp.servicesMenu = servicesMenu
        appMenu.addItem(.separator())
        add(appMenu, "Memo 가리기", "hide:", "h")
        add(appMenu, "기타 가리기", "hideOtherApplications:", "h", [.command, .option])
        add(appMenu, "모두 보기", "unhideAllApplications:")
        appMenu.addItem(.separator())
        add(appMenu, "Memo 종료", "terminate:", "q")
        attach(appMenu, to: mainMenu)

        // 파일
        let fileMenu = NSMenu(title: "파일")
        add(fileMenu, "새로운 메모", "newDocument:", "n")
        add(fileMenu, "열기…", "openDocument:", "o")
        let recentMenu = NSMenu(title: "최근 사용 열기")
        recentMenu.delegate = self
        add(fileMenu, "최근 사용 열기", nil).submenu = recentMenu
        fileMenu.addItem(.separator())
        add(fileMenu, "닫기", "performClose:", "w")
        add(fileMenu, "저장…", "saveDocument:", "s")
        add(fileMenu, "다른 이름으로 저장…", "saveDocumentAs:", "s", [.command, .shift])
        fileMenu.addItem(.separator())
        add(fileMenu, "페이지 설정…", "runPageLayout:", "p", [.command, .shift])
        add(fileMenu, "프린트…", "printDocument:", "p")
        attach(fileMenu, to: mainMenu)

        // 편집
        let editMenu = NSMenu(title: "편집")
        add(editMenu, "실행 취소", "undo:", "z")
        add(editMenu, "실행 복귀", "redo:", "z", [.command, .shift])
        editMenu.addItem(.separator())
        add(editMenu, "오려두기", "cut:", "x")
        add(editMenu, "복사하기", "copy:", "c")
        add(editMenu, "붙여넣기", "paste:", "v")
        add(editMenu, "삭제", "delete:")
        add(editMenu, "모두 선택", "selectAll:", "a")
        editMenu.addItem(.separator())
        let finder = "performTextFinderAction:"
        add(editMenu, "찾기…", finder, "f").tag = NSTextFinder.Action.showFindInterface.rawValue
        add(editMenu, "찾아 바꾸기…", finder, "f", [.command, .option]).tag = NSTextFinder.Action.showReplaceInterface.rawValue
        add(editMenu, "다음 찾기", finder, "g").tag = NSTextFinder.Action.nextMatch.rawValue
        add(editMenu, "이전 찾기", finder, "g", [.command, .shift]).tag = NSTextFinder.Action.previousMatch.rawValue
        attach(editMenu, to: mainMenu)

        // 윈도우
        let windowMenu = NSMenu(title: "윈도우")
        add(windowMenu, "최소화", "performMiniaturize:", "m")
        add(windowMenu, "확대/축소", "performZoom:")
        add(windowMenu, "전체 화면 시작", "toggleFullScreen:", "f", [.command, .control])
        windowMenu.addItem(.separator())
        add(windowMenu, "모두 앞으로 가져오기", "arrangeInFront:")
        attach(windowMenu, to: mainMenu)
        NSApp.windowsMenu = windowMenu

        return mainMenu
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: String?, _ key: String = "",
                     _ modifiers: NSEvent.ModifierFlags = [.command]) -> NSMenuItem {
        let selector = action.map { NSSelectorFromString($0) }
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        menu.addItem(item)
        return item
    }

    private func attach(_ menu: NSMenu, to mainMenu: NSMenu) {
        let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        item.submenu = menu
        mainMenu.addItem(item)
    }

    // MARK: 최근 사용 열기

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let urls = NSDocumentController.shared.recentDocumentURLs
        for url in urls {
            let item = NSMenuItem(title: FileManager.default.displayName(atPath: url.path),
                                  action: #selector(openRecent(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = url
            item.toolTip = url.path
            menu.addItem(item)
        }
        if !urls.isEmpty { menu.addItem(.separator()) }
        let clear = NSMenuItem(title: "메뉴 지우기", action: #selector(clearRecent(_:)), keyEquivalent: "")
        clear.target = self
        menu.addItem(clear)
    }

    @objc private func openRecent(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, error in
            if let error = error { _ = NSApp.presentError(error) }
        }
    }

    @objc private func clearRecent(_ sender: NSMenuItem) {
        NSDocumentController.shared.clearRecentDocuments(sender)
    }
}

let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.run()
