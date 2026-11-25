import Foundation
import MediaCore

// mmcli [--in-place] [--ffmpeg PATH] [--ffprobe PATH] [--jobs N] <folder or files>...
// Same conversion as the app, for testing from a terminal or CI.
// Default: copies into "_compact". --in-place: shrinks the files themselves (originals to the Trash).

final class Stats: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var converted = 0
    private(set) var copied = 0
    private(set) var unchanged = 0
    private(set) var alreadyDone = 0
    private(set) var failed = 0
    private(set) var inputBytes: Int64 = 0
    private(set) var outputBytes: Int64 = 0

    func add(_ result: ItemResult, label: String) {
        lock.lock()
        defer { lock.unlock() }
        switch result.outcome {
        case .converted:
            converted += 1
            print("conv\t\(label)")
        case .copied:
            copied += 1
            print("copy\t\(label)")
        case .unchanged:
            unchanged += 1
            print("keep\t\(label)")
        case .alreadyDone:
            alreadyDone += 1
        case .failed(let message):
            failed += 1
            print("FAIL\t\(label)\t\(message)")
        }
        inputBytes += result.inputBytes
        outputBytes += result.outputBytes
    }
}

var remaining = Array(CommandLine.arguments.dropFirst())
var ffmpegName = "ffmpeg"
var ffprobeName = "ffprobe"
var jobCount = 4
var inPlace = false
var inputs: [URL] = []

while !remaining.isEmpty {
    let argument = remaining.removeFirst()
    switch argument {
    case "--ffmpeg":
        if !remaining.isEmpty { ffmpegName = remaining.removeFirst() }
    case "--ffprobe":
        if !remaining.isEmpty { ffprobeName = remaining.removeFirst() }
    case "--in-place":
        inPlace = true
    case "--jobs":
        if !remaining.isEmpty { jobCount = Int(remaining.removeFirst()) ?? 4 }
    default:
        inputs.append(URL(fileURLWithPath: argument))
    }
}

guard !inputs.isEmpty else {
    print("usage: mmcli [--in-place] [--ffmpeg PATH] [--ffprobe PATH] [--jobs N] <folder or files>...")
    exit(2)
}
guard let ffmpeg = findExecutable(ffmpegName), let ffprobe = findExecutable(ffprobeName) else {
    print("ffmpeg / ffprobe not found")
    exit(2)
}

let converter = Converter(ffmpeg: ffmpeg, ffprobe: ffprobe, settings: ConvertSettings())
let stats = Stats()

for plan in Planner.makePlans(for: inputs, replaceOriginals: inPlace) {
    print("== \(plan.name): \(plan.items.count) files -> \(plan.outputRoot.path)")
    let queue = OperationQueue()
    queue.maxConcurrentOperationCount = max(1, jobCount)
    for item in plan.items {
        queue.addOperation {
            let result = converter.process(item, in: plan)
            stats.add(result, label: item.relativePath)
        }
    }
    queue.waitUntilAllOperationsAreFinished()
}

print("converted \(stats.converted), copied \(stats.copied), unchanged \(stats.unchanged), already done \(stats.alreadyDone), failed \(stats.failed)")
print("bytes \(stats.inputBytes) -> \(stats.outputBytes)")
exit(stats.failed > 0 ? 1 : 0)
