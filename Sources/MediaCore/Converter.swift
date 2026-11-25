import Foundation

public enum ItemOutcome: Sendable {
    case converted
    case copied
    case unchanged     // already small enough, left as it is
    case alreadyDone   // done by an earlier run
    case failed(String)
}

public struct ItemResult: Sendable {
    public let outcome: ItemOutcome
    public let inputBytes: Int64
    public let outputBytes: Int64

    public var isFailure: Bool {
        if case .failed = outcome { return true }
        return false
    }
}

/// Converts one planned file at a time. Safe to use from several threads at once.
public final class Converter: @unchecked Sendable {
    public let ffmpeg: URL
    public let ffprobe: URL
    public let settings: ConvertSettings

    public init(ffmpeg: URL, ffprobe: URL, settings: ConvertSettings) {
        self.ffmpeg = ffmpeg
        self.ffprobe = ffprobe
        self.settings = settings.sanitized
    }

    /// Runs the item the way its plan says: in place, or as a copy under the plan's output folder.
    public func process(_ item: PlanItem, in plan: Plan) -> ItemResult {
        return plan.replacesOriginals ? processInPlace(item) : process(item, outputRoot: plan.outputRoot)
    }

    // MARK: - In place

    /// Shrinks the file where it is. The original, and a same-named file ES-DE was ignoring
    /// (foo.jpg next to foo.png), go to the Trash. Files that already fit are left alone.
    public func processInPlace(_ item: PlanItem) -> ItemResult {
        let source = item.source
        guard FileManager.default.fileExists(atPath: source.path) else {
            // Gone since planning (for example handled by an earlier drop of the same folder).
            return ItemResult(outcome: .alreadyDone, inputBytes: 0, outputBytes: 0)
        }
        let inputBytes = Converter.fileSize(source)
        let directory = source.deletingLastPathComponent()
        let name = source.lastPathComponent
        let base = Planner.baseName(name)
        let ext = Planner.fileExtension(name)

        switch item.kind {
        case .copy:
            return unchanged(inputBytes)

        case .video:
            guard let info = probe(source, ffprobe: ffprobe) else {
                return keptOriginal(inputBytes, "영상 정보를 읽지 못했어요")
            }
            if videoFits(info, ext: ext) {
                return unchanged(inputBytes)
            }
            return replace(source, with: directory.appendingPathComponent(base + ".mp4"),
                           arguments: videoArguments(info), inputBytes: inputBytes)

        case .cover, .screen, .background, .autoImage:
            guard let info = probe(source, ffprobe: ffprobe) else {
                return keptOriginal(inputBytes, "이미지 정보를 읽지 못했어요")
            }
            let box = imageBox(item.kind, info)
            if info.width <= box.width && info.height <= box.height {
                return unchanged(inputBytes)
            }
            let keepTransparency = hasTransparency(source, pixelFormat: info.pixelFormat)
            let destination = directory.appendingPathComponent(base + (keepTransparency ? ".png" : ".jpg"))
            return replace(source, with: destination, arguments: imageArguments(box, jpeg: !keepTransparency),
                           inputBytes: inputBytes)
        }
    }

    /// Converts next to the original, then swaps: original to the Trash, new file into place.
    /// If anything fails, the original is put back and nothing changes.
    private func replace(_ source: URL, with destination: URL, arguments: [String], inputBytes: Int64) -> ItemResult {
        let fm = FileManager.default
        let sameFile = destination.path.lowercased() == source.path.lowercased()
        if !sameFile && fm.fileExists(atPath: destination.path) {
            let sourceExt = Planner.fileExtension(source.lastPathComponent)
            let destinationExt = Planner.fileExtension(destination.lastPathComponent)
            // Only a same-named file that ES-DE was ignoring may be replaced.
            guard Planner.outranks(sourceExt, destinationExt) else {
                return keptOriginal(inputBytes, "같은 이름의 \(destination.lastPathComponent) 파일이 있어요")
            }
        }

        let temporary = Converter.temporaryURL(next: destination)
        let fullArguments = ["-nostdin", "-v", "error", "-y", "-i", "file:" + source.path]
            + arguments
            + ["file:" + temporary.path]
        let result = runTool(ffmpeg, fullArguments, capture: .stderr)
        guard result.status == 0 && Converter.fileSize(temporary) > 0 else {
            try? fm.removeItem(at: temporary)
            return keptOriginal(inputBytes, "변환하지 못했어요: " + Converter.lastLine(result.output))
        }

        var trashed: [(original: URL, inTrash: URL)] = []
        do {
            if let inTrash = try Converter.moveToTrash(source) {
                trashed.append((original: source, inTrash: inTrash))
            }
            if !sameFile && fm.fileExists(atPath: destination.path) {
                if let inTrash = try Converter.moveToTrash(destination) {
                    trashed.append((original: destination, inTrash: inTrash))
                }
            }
            try fm.moveItem(at: temporary, to: destination)
        } catch {
            for entry in trashed.reversed() {
                try? fm.moveItem(at: entry.inTrash, to: entry.original)
            }
            try? fm.removeItem(at: temporary)
            return keptOriginal(inputBytes, "휴지통으로 옮기지 못했어요: \(error.localizedDescription)")
        }
        return ItemResult(outcome: .converted, inputBytes: inputBytes, outputBytes: Converter.fileSize(destination))
    }

    private func unchanged(_ inputBytes: Int64) -> ItemResult {
        return ItemResult(outcome: .unchanged, inputBytes: inputBytes, outputBytes: inputBytes)
    }

    /// A failure that leaves the original exactly as it was.
    private func keptOriginal(_ inputBytes: Int64, _ reason: String) -> ItemResult {
        return ItemResult(outcome: .failed(reason + " (원본 그대로)"), inputBytes: inputBytes, outputBytes: inputBytes)
    }

    // MARK: - Copy mode

    /// Writes the result under `outputRoot` and never touches the original.
    public func process(_ item: PlanItem, outputRoot: URL) -> ItemResult {
        let fm = FileManager.default
        let source = item.source
        let inputBytes = Converter.fileSize(source)
        let relativeDirectory = Converter.parentPath(item.relativePath)
        let outDirectory = relativeDirectory.isEmpty
            ? outputRoot
            : outputRoot.appendingPathComponent(relativeDirectory, isDirectory: true)
        do {
            try fm.createDirectory(at: outDirectory, withIntermediateDirectories: true)
        } catch {
            return ItemResult(outcome: .failed("폴더를 만들 수 없어요: \(error.localizedDescription)"),
                              inputBytes: inputBytes, outputBytes: 0)
        }

        let name = source.lastPathComponent
        let base = Planner.baseName(name)
        let ext = Planner.fileExtension(name)
        let sameName = outDirectory.appendingPathComponent(name)

        switch item.kind {
        case .copy:
            if fm.fileExists(atPath: sameName.path) {
                return alreadyDone(inputBytes, sameName)
            }
            return copy(source, to: sameName, inputBytes: inputBytes, outcome: .copied)

        case .video:
            let destination = outDirectory.appendingPathComponent(base + ".mp4")
            if fm.fileExists(atPath: destination.path) {
                return alreadyDone(inputBytes, destination)
            }
            if ext != "mp4" && fm.fileExists(atPath: sameName.path) {
                return alreadyDone(inputBytes, sameName)
            }
            guard let info = probe(source, ffprobe: ffprobe) else {
                return copy(source, to: sameName, inputBytes: inputBytes,
                            outcome: .failed("영상 정보를 읽지 못해 원본을 복사했어요"))
            }
            if videoFits(info, ext: ext) {
                return copy(source, to: sameName, inputBytes: inputBytes, outcome: .copied)
            }
            return encode(source, to: destination, arguments: videoArguments(info),
                          inputBytes: inputBytes, fallback: sameName)

        case .cover, .screen, .background, .autoImage:
            let candidates = [
                sameName,
                outDirectory.appendingPathComponent(base + ".jpg"),
                outDirectory.appendingPathComponent(base + ".png"),
            ]
            for candidate in candidates where fm.fileExists(atPath: candidate.path) {
                return alreadyDone(inputBytes, candidate)
            }
            guard let info = probe(source, ffprobe: ffprobe) else {
                return copy(source, to: sameName, inputBytes: inputBytes,
                            outcome: .failed("이미지 정보를 읽지 못해 원본을 복사했어요"))
            }
            let box = imageBox(item.kind, info)
            if info.width <= box.width && info.height <= box.height {
                // Already small: keep the original file untouched.
                return copy(source, to: sameName, inputBytes: inputBytes, outcome: .copied)
            }
            let keepTransparency = hasTransparency(source, pixelFormat: info.pixelFormat)
            let destination = outDirectory.appendingPathComponent(base + (keepTransparency ? ".png" : ".jpg"))
            return encode(source, to: destination, arguments: imageArguments(box, jpeg: !keepTransparency),
                          inputBytes: inputBytes, fallback: sameName)
        }
    }

    private func encode(_ source: URL, to destination: URL, arguments: [String],
                        inputBytes: Int64, fallback: URL) -> ItemResult {
        let fm = FileManager.default
        let temporary = Converter.temporaryURL(next: destination)
        let fullArguments = ["-nostdin", "-v", "error", "-y", "-i", "file:" + source.path]
            + arguments
            + ["file:" + temporary.path]
        let result = runTool(ffmpeg, fullArguments, capture: .stderr)
        if result.status == 0 && Converter.fileSize(temporary) > 0 {
            do {
                if fm.fileExists(atPath: destination.path) {
                    try fm.removeItem(at: destination)
                }
                try fm.moveItem(at: temporary, to: destination)
                return ItemResult(outcome: .converted, inputBytes: inputBytes,
                                  outputBytes: Converter.fileSize(destination))
            } catch {
                try? fm.removeItem(at: temporary)
                return copy(source, to: fallback, inputBytes: inputBytes,
                            outcome: .failed("저장하지 못해 원본을 복사했어요: \(error.localizedDescription)"))
            }
        }
        try? fm.removeItem(at: temporary)
        return copy(source, to: fallback, inputBytes: inputBytes,
                    outcome: .failed("변환하지 못해 원본을 복사했어요: " + Converter.lastLine(result.output)))
    }

    /// Copies through a temporary name so an interrupted copy never looks finished.
    private func copy(_ source: URL, to destination: URL, inputBytes: Int64, outcome: ItemOutcome) -> ItemResult {
        let fm = FileManager.default
        let temporary = Converter.temporaryURL(next: destination)
        do {
            try fm.copyItem(at: source, to: temporary)
            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            try fm.moveItem(at: temporary, to: destination)
            return ItemResult(outcome: outcome, inputBytes: inputBytes, outputBytes: Converter.fileSize(destination))
        } catch {
            try? fm.removeItem(at: temporary)
            return ItemResult(outcome: .failed("복사하지 못했어요: \(error.localizedDescription)"),
                              inputBytes: inputBytes, outputBytes: 0)
        }
    }

    private func alreadyDone(_ inputBytes: Int64, _ existing: URL) -> ItemResult {
        return ItemResult(outcome: .alreadyDone, inputBytes: inputBytes, outputBytes: Converter.fileSize(existing))
    }

    // MARK: - Decisions

    private func imageBox(_ kind: ItemKind, _ info: MediaInfo) -> (width: Int, height: Int) {
        let s = settings
        switch kind {
        case .cover:
            return (s.coverMax, s.coverMax)
        case .screen:
            return (s.screenWidth, s.screenHeight)
        case .background:
            return (s.backgroundWidth, s.backgroundHeight)
        default:
            return info.height > info.width ? (s.coverMax, s.coverMax) : (s.screenWidth, s.screenHeight)
        }
    }

    private func videoFits(_ info: MediaInfo, ext: String) -> Bool {
        let shortSide = min(info.width, info.height)
        return ext == "mp4"
            && info.codec == "h264"
            && shortSide <= settings.videoShortSide
            && info.fps <= Double(settings.videoFPS) + 0.5
    }

    /// True when the image really has see-through pixels (an alpha channel alone is not enough).
    private func hasTransparency(_ file: URL, pixelFormat: String) -> Bool {
        guard pixelFormat.contains("a") else { return false }
        let arguments = [
            "-nostdin", "-v", "error",
            "-i", "file:" + file.path,
            "-vf", "format=rgba,alphaextract,signalstats,metadata=print:key=lavfi.signalstats.YMIN:file=-",
            "-f", "null", "-",
        ]
        let result = runTool(ffmpeg, arguments, capture: .stdout)
        let text = String(decoding: result.output, as: UTF8.self)
        guard let range = text.range(of: "YMIN=") else { return false }
        let digits = text[range.upperBound...].prefix(while: { $0.isNumber })
        guard let minimumAlpha = Int(digits) else { return false }
        return minimumAlpha < 250
    }

    // MARK: - ffmpeg arguments

    private func imageArguments(_ box: (width: Int, height: Int), jpeg: Bool) -> [String] {
        var arguments = [
            "-vf", "scale='min(\(box.width),iw)':'min(\(box.height),ih)':force_original_aspect_ratio=decrease:flags=lanczos",
            "-frames:v", "1",
            "-update", "1",
        ]
        if jpeg {
            arguments += ["-c:v", "mjpeg", "-q:v", String(settings.jpegQuality)]
        } else {
            arguments += ["-c:v", "png"]
        }
        arguments += ["-f", "image2"]
        return arguments
    }

    private func videoArguments(_ info: MediaInfo) -> [String] {
        let side = settings.videoShortSide
        // Landscape: limit the height. Portrait (e.g. DS dual screen): limit the width.
        let scale = info.height > info.width
            ? "scale='trunc(min(\(side),iw)/2)*2':-2"
            : "scale=-2:'trunc(min(\(side),ih)/2)*2'"
        return [
            "-map", "0:v:0", "-map", "0:a:0?",
            "-vf", scale,
            "-fpsmax", String(settings.videoFPS),
            "-c:v", "libx264", "-preset", "veryfast", "-crf", String(settings.videoCRF),
            "-pix_fmt", "yuv420p",
            "-c:a", "aac", "-b:a", "96k", "-ac", "2",
            "-movflags", "+faststart",
            "-f", "mp4",
        ]
    }

    // MARK: - Helpers

    /// Moves a file to the Trash and returns where it ended up (nil if the system does not say).
    static func moveToTrash(_ url: URL) throws -> URL? {
        #if canImport(Darwin)
        var resulting: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &resulting)
        return resulting as URL?
        #else
        throw CocoaError(.featureUnsupported)
        #endif
    }

    static func temporaryURL(next destination: URL) -> URL {
        let ext = Planner.fileExtension(destination.lastPathComponent)
        let name = Planner.temporaryPrefix + UUID().uuidString + (ext.isEmpty ? "" : "." + ext)
        return destination.deletingLastPathComponent().appendingPathComponent(name)
    }

    static func lastLine(_ output: Data) -> String {
        return String(decoding: output, as: UTF8.self)
            .split(separator: "\n").last.map(String.init) ?? "알 수 없는 오류"
    }

    static func fileSize(_ url: URL) -> Int64 {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber
        else {
            return 0
        }
        return size.int64Value
    }

    /// "ps2/covers/Game.png" -> "ps2/covers"; "Game.png" -> ""
    static func parentPath(_ relativePath: String) -> String {
        guard let slash = relativePath.lastIndex(of: "/") else { return "" }
        return String(relativePath[..<slash])
    }
}
