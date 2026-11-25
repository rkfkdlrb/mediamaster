import Foundation

public enum ItemKind: String, Sendable {
    case cover       // covers, back covers, 3D boxes, physical media, marquees
    case screen      // screenshots, title screens, miximages
    case background  // fanart
    case autoImage   // an image outside the ES-DE folders: portrait -> cover size, landscape -> screen size
    case video
    case copy        // anything else: copied unchanged (copy mode only)
}

public struct PlanItem: Sendable {
    public let source: URL
    /// Path relative to the plan's root, with the original file name.
    public let relativePath: String
    public let kind: ItemKind
}

public struct Plan: Sendable {
    public let name: String
    /// Copy mode: the "_compact" (or "compact") folder that receives the results.
    /// In place: the dropped folder, or the folder that holds the dropped files.
    public let outputRoot: URL
    public let replacesOriginals: Bool
    public let items: [PlanItem]
}

public enum Planner {
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "webp", "bmp", "tif", "tiff"]
    static let videoExtensions: Set<String> = ["mp4", "mkv", "avi", "wmv", "mov", "webm", "m4v", "mpg", "mpeg", "flv", "ts"]
    /// ES-DE looks for media in this order and ignores lower-priority files with the same name.
    static let esdeImageOrder = ["png", "jpg", "webp"]
    static let esdeVideoOrder = ["mp4", "mkv", "avi", "wmv", "mov", "webm", "m4v"]

    static let coverFolders: Set<String> = ["covers", "backcovers", "3dboxes", "physicalmedia", "marquees"]
    static let screenFolders: Set<String> = ["screenshots", "titlescreens", "miximages"]
    static let backgroundFolders: Set<String> = ["fanart"]
    static let ignoredNames: Set<String> = [".DS_Store", "Thumbs.db", "desktop.ini"]
    static let temporaryPrefix = ".mmtmp-"

    /// One plan per dropped folder, plus one plan per folder of dropped loose files.
    /// In place, the files are shrunk where they are. In copy mode, folder "X" goes to a
    /// sibling "X_compact" and loose files go to a "compact" folder next to them.
    public static func makePlans(for urls: [URL], replaceOriginals: Bool) -> [Plan] {
        let fm = FileManager.default
        var plans: [Plan] = []
        var looseByParent: [String: [URL]] = [:]
        var parentOrder: [String] = []

        for url in urls {
            let file = url.standardizedFileURL
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: file.path, isDirectory: &isDirectory) else { continue }
            if isDirectory.boolValue {
                plans.append(folderPlan(file, inPlace: replaceOriginals))
            } else {
                let parent = file.deletingLastPathComponent().path
                if looseByParent[parent] == nil {
                    parentOrder.append(parent)
                }
                looseByParent[parent, default: []].append(file)
            }
        }

        for parent in parentOrder {
            let files = looseByParent[parent] ?? []
            let parentURL = URL(fileURLWithPath: parent, isDirectory: true)
            let outputRoot = replaceOriginals
                ? parentURL
                : parentURL.appendingPathComponent("compact", isDirectory: true)
            if replaceOriginals {
                removeTemporaries(directlyIn: parentURL)
            } else {
                removeTemporaries(under: outputRoot)
            }
            var items: [PlanItem] = []
            for file in files {
                let name = file.lastPathComponent
                if ignoredNames.contains(name) || name.hasPrefix("._") || name.hasPrefix(temporaryPrefix) { continue }
                guard let kind = classify(path: file.path) else { continue }
                if replaceOriginals && kind == .copy { continue }
                if isShadowed(file) { continue }
                items.append(PlanItem(source: file, relativePath: name, kind: kind))
            }
            let name = files.count == 1 ? files[0].lastPathComponent : "파일 \(files.count)개"
            plans.append(Plan(name: name, outputRoot: outputRoot, replacesOriginals: replaceOriginals, items: items))
        }
        return plans
    }

    static func folderPlan(_ root: URL, inPlace: Bool) -> Plan {
        let fm = FileManager.default
        let outputRoot = inPlace
            ? root
            : root.deletingLastPathComponent().appendingPathComponent(root.lastPathComponent + "_compact", isDirectory: true)
        if !inPlace {
            removeTemporaries(under: outputRoot)
        }

        let subpaths = (try? fm.subpathsOfDirectory(atPath: root.path)) ?? []
        var items: [PlanItem] = []
        for relativePath in subpaths.sorted() {
            let components = relativePath.split(separator: "/").map(String.init)
            guard let fileName = components.last else { continue }
            if components.count > 1 && shouldSkipTopLevel(components[0]) { continue }
            if components.dropLast().contains(where: { $0.hasPrefix(".") }) { continue }
            if fileName.hasPrefix(temporaryPrefix) {
                // Left behind by an interrupted in-place run.
                if inPlace {
                    try? fm.removeItem(at: root.appendingPathComponent(relativePath))
                }
                continue
            }
            if ignoredNames.contains(fileName) || fileName.hasPrefix("._") { continue }

            let file = root.appendingPathComponent(relativePath)
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: file.path, isDirectory: &isDirectory), !isDirectory.boolValue else { continue }
            guard let kind = classify(path: relativePath) else { continue }
            if inPlace && kind == .copy { continue }
            if isShadowed(file) { continue }
            items.append(PlanItem(source: file, relativePath: relativePath, kind: kind))
        }
        return Plan(name: root.lastPathComponent, outputRoot: outputRoot, replacesOriginals: inPlace, items: items)
    }

    /// Top-level folders that are not game media: ES-DE's orphaned-media folder,
    /// earlier outputs and hidden folders.
    static func shouldSkipTopLevel(_ name: String) -> Bool {
        return name == "CLEANUP" || name.hasPrefix("_") || name.hasPrefix(".") || name.hasSuffix("_compact")
    }

    /// Decides how a file is handled from its extension and the ES-DE folder it sits in.
    static func classify(path: String) -> ItemKind? {
        let components = path.split(separator: "/").map { $0.lowercased() }
        guard let name = components.last else { return nil }
        let ext = fileExtension(name)
        if videoExtensions.contains(ext) {
            return .video
        }
        if imageExtensions.contains(ext) {
            let folders = Set(components.dropLast())
            if !folders.isDisjoint(with: coverFolders) { return .cover }
            if !folders.isDisjoint(with: screenFolders) { return .screen }
            if !folders.isDisjoint(with: backgroundFolders) { return .background }
            return .autoImage
        }
        return .copy
    }

    /// True when ES-DE would use a same-named file with a higher-priority extension instead of this one.
    static func isShadowed(_ file: URL) -> Bool {
        let name = file.lastPathComponent
        let ext = fileExtension(name)
        let order: [String]
        if esdeImageOrder.contains(ext) {
            order = esdeImageOrder
        } else if esdeVideoOrder.contains(ext) {
            order = esdeVideoOrder
        } else {
            return false
        }
        let directory = file.deletingLastPathComponent()
        let base = baseName(name)
        for candidate in order {
            if candidate == ext { return false }
            if FileManager.default.fileExists(atPath: directory.appendingPathComponent(base + "." + candidate).path) {
                return true
            }
        }
        return false
    }

    /// True when ES-DE prefers extension `a` over `b` for files with the same name (png over jpg).
    static func outranks(_ a: String, _ b: String) -> Bool {
        for order in [esdeImageOrder, esdeVideoOrder] {
            if let i = order.firstIndex(of: a), let j = order.firstIndex(of: b) {
                return i < j
            }
        }
        return false
    }

    /// Deletes temporary files left behind by an interrupted run, anywhere under the folder.
    static func removeTemporaries(under folder: URL) {
        let fm = FileManager.default
        guard let subpaths = try? fm.subpathsOfDirectory(atPath: folder.path) else { return }
        for relativePath in subpaths {
            let name = relativePath.split(separator: "/").last.map(String.init) ?? relativePath
            if name.hasPrefix(temporaryPrefix) {
                try? fm.removeItem(at: folder.appendingPathComponent(relativePath))
            }
        }
    }

    /// Same, but only directly inside the folder (used next to loose files).
    static func removeTemporaries(directlyIn folder: URL) {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: folder.path) else { return }
        for name in names where name.hasPrefix(temporaryPrefix) {
            try? fm.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    /// "Game (USA).png" -> "png"; ".nomedia" -> ""
    static func fileExtension(_ name: String) -> String {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return "" }
        return String(name[name.index(after: dot)...]).lowercased()
    }

    /// "Game (USA).png" -> "Game (USA)"
    static func baseName(_ name: String) -> String {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return name }
        return String(name[..<dot])
    }
}
