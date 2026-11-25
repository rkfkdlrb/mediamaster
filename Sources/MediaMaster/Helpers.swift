import Foundation
import Darwin

/// Finds the ffmpeg / ffprobe that ship inside the app (Contents/Resources/bin).
enum Helpers {
    private static var cached: (ffmpeg: URL, ffprobe: URL)?

    static func locate() -> (ffmpeg: URL, ffprobe: URL)? {
        if let cached = cached {
            return cached
        }
        let found = bundled() ?? installed()
        cached = found
        return found
    }

    private static func bundled() -> (ffmpeg: URL, ffprobe: URL)? {
        let fm = FileManager.default
        guard let bin = Bundle.main.resourceURL?.appendingPathComponent("bin", isDirectory: true) else { return nil }
        let ffmpeg = bin.appendingPathComponent("ffmpeg")
        let ffprobe = bin.appendingPathComponent("ffprobe")
        guard fm.isExecutableFile(atPath: ffmpeg.path), fm.isExecutableFile(atPath: ffprobe.path) else { return nil }

        // Downloaded apps carry a quarantine flag that would block running the tools.
        if clearQuarantine(ffmpeg) && clearQuarantine(ffprobe) {
            return (ffmpeg, ffprobe)
        }

        // The app runs from a read-only place (for example straight from Downloads):
        // run private copies from Application Support instead.
        guard let support = try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                        appropriateFor: nil, create: true)
            .appendingPathComponent("MediaMaster/bin", isDirectory: true)
        else {
            return nil
        }
        try? fm.createDirectory(at: support, withIntermediateDirectories: true)
        var copies: [URL] = []
        for tool in [ffmpeg, ffprobe] {
            let target = support.appendingPathComponent(tool.lastPathComponent)
            if size(of: target) != size(of: tool) {
                try? fm.removeItem(at: target)
                guard (try? fm.copyItem(at: tool, to: target)) != nil else { return nil }
            }
            _ = clearQuarantine(target)
            copies.append(target)
        }
        return (copies[0], copies[1])
    }

    /// Fallback: Homebrew installs.
    private static func installed() -> (ffmpeg: URL, ffprobe: URL)? {
        for directory in ["/opt/homebrew/bin", "/usr/local/bin"] {
            let ffmpeg = URL(fileURLWithPath: directory).appendingPathComponent("ffmpeg")
            let ffprobe = URL(fileURLWithPath: directory).appendingPathComponent("ffprobe")
            if FileManager.default.isExecutableFile(atPath: ffmpeg.path),
               FileManager.default.isExecutableFile(atPath: ffprobe.path) {
                return (ffmpeg, ffprobe)
            }
        }
        return nil
    }

    /// True when the file no longer carries the quarantine flag.
    private static func clearQuarantine(_ url: URL) -> Bool {
        let attribute = "com.apple.quarantine"
        if getxattr(url.path, attribute, nil, 0, 0, 0) < 0 {
            return true
        }
        return removexattr(url.path, attribute, 0) == 0
    }

    private static func size(of url: URL) -> Int64 {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.int64Value ?? -1
    }
}
