import Foundation
import MediaCore

/// One dropped folder (or group of loose files) and its progress.
final class ConversionJob: ObservableObject, Identifiable {
    enum State {
        case waiting
        case running
        case finished
    }

    let id = UUID()
    let plan: Plan
    @Published var state: State = .waiting
    @Published var done = 0
    @Published var failed = 0
    @Published var inputBytes: Int64 = 0
    @Published var outputBytes: Int64 = 0
    @Published var current = ""

    init(plan: Plan) {
        self.plan = plan
    }

    var total: Int {
        return plan.items.count
    }
}

/// App state. All properties are changed on the main thread.
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var jobs: [ConversionJob] = []
    @Published var showSettings = false
    @Published var message: String? = nil
    @Published var settings: ConvertSettings {
        didSet { saveSettings() }
    }

    private var isRunning = false
    private var queue: OperationQueue?
    private static let settingsKey = "ConvertSettings.v1"
    /// Set once version 1.2 has moved an old saved 240p video setting to the new 360p default.
    private static let video360MigratedKey = "VideoDefault360.migrated"

    init() {
        settings = AppModel.loadSettings()
    }

    /// Plans the dropped items in the background, then queues them.
    func add(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let replaceOriginals = settings.replaceOriginals
        DispatchQueue.global(qos: .userInitiated).async {
            let plans = Planner.makePlans(for: urls, replaceOriginals: replaceOriginals).filter { !$0.items.isEmpty }
            DispatchQueue.main.async {
                if plans.isEmpty {
                    self.message = "이미지나 영상을 찾지 못했어요."
                    return
                }
                self.message = nil
                self.jobs.append(contentsOf: plans.map { ConversionJob(plan: $0) })
                self.startNext()
            }
        }
    }

    func clearFinished() {
        jobs.removeAll { $0.state == .finished }
    }

    private func startNext() {
        guard !isRunning, let job = jobs.first(where: { $0.state == .waiting }) else { return }
        guard let tools = Helpers.locate() else {
            message = "ffmpeg를 찾을 수 없어요. 앱을 다시 내려받아 주세요."
            return
        }
        isRunning = true
        job.state = .running

        let converter = Converter(ffmpeg: tools.ffmpeg, ffprobe: tools.ffprobe, settings: settings)
        let plan = job.plan
        let queue = OperationQueue()
        queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = max(2, min(6, ProcessInfo.processInfo.activeProcessorCount - 2))
        self.queue = queue

        for item in plan.items {
            queue.addOperation {
                let result = converter.process(item, in: plan)
                DispatchQueue.main.async {
                    job.done += 1
                    if result.isFailure {
                        job.failed += 1
                    }
                    job.inputBytes += result.inputBytes
                    job.outputBytes += result.outputBytes
                    job.current = item.source.lastPathComponent
                    if job.done >= job.total {
                        job.state = .finished
                        self.isRunning = false
                        self.queue = nil
                        self.objectWillChange.send()
                        self.startNext()
                    }
                }
            }
        }
    }

    // MARK: - Settings

    private static func loadSettings() -> ConvertSettings {
        let defaults = UserDefaults.standard
        let needsVideoMigration = !defaults.bool(forKey: video360MigratedKey)
        defaults.set(true, forKey: video360MigratedKey)
        guard let data = defaults.data(forKey: settingsKey),
              var saved = try? JSONDecoder().decode(ConvertSettings.self, from: data)
        else {
            return ConvertSettings()
        }
        // Versions before 1.2 saved 240p as the video size; move it to the new 360p default once.
        if needsVideoMigration && saved.videoShortSide == 240 {
            saved.videoShortSide = 360
            if let updated = try? JSONEncoder().encode(saved) {
                defaults.set(updated, forKey: settingsKey)
            }
        }
        return saved
    }

    private func saveSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: AppModel.settingsKey)
        }
    }
}

extension ConvertSettings {
    var summary: String {
        let mode = replaceOriginals ? "원본 바로 줄이기" : "사본 만들기"
        return "\(mode) · 커버 \(coverMax) · 스크린샷 \(screenWidth)×\(screenHeight) · 영상 \(videoShortSide)p \(videoFPS)fps"
    }
}
