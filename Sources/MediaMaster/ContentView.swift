import SwiftUI
import AppKit
import UniformTypeIdentifiers
import MediaCore

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: 14) {
            dropZone
            if let message = model.message {
                Text(message)
                    .font(.callout)
                    .foregroundColor(.orange)
            }
            if !model.jobs.isEmpty {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(model.jobs) { job in
                            JobRow(job: job)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            footer
        }
        .padding(20)
        .frame(minWidth: 540, minHeight: 460)
        .sheet(isPresented: $model.showSettings) {
            SettingsView()
                .environmentObject(model)
        }
    }

    private var dropZone: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(isTargeted ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.03))
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(isTargeted ? Color.accentColor : Color.secondary.opacity(0.45),
                              style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
            VStack(spacing: 10) {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundColor(isTargeted ? Color.accentColor : Color.secondary)
                Text("이미지·영상 파일이나 폴더를 여기에 놓으세요")
                    .font(.headline)
                Text(model.settings.replaceOriginals
                     ? "ES-DE의 downloaded_media 폴더를 통째로 넣어도 돼요.\n넣은 파일을 그 자리에서 줄이고, 바뀌기 전 원본은 휴지통으로 보내요."
                     : "ES-DE의 downloaded_media 폴더를 통째로 넣어도 돼요.\n결과는 원본 옆 ‘_compact’ 폴더에 만들어지고, 원본은 그대로 둬요.")
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
        }
        .frame(height: 190)
        .onDrop(of: [UTType.fileURL], isTargeted: $isTargeted) { providers in
            receive(providers)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text(model.settings.summary)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
            Spacer()
            if model.jobs.contains(where: { $0.state == .finished }) {
                Button("완료 항목 지우기") {
                    model.clearFinished()
                }
            }
            Button {
                model.showSettings = true
            } label: {
                Label("설정", systemImage: "slider.horizontal.3")
            }
        }
    }

    private func receive(_ providers: [NSItemProvider]) -> Bool {
        let collector = URLCollector()
        let group = DispatchGroup()
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url = url {
                    collector.append(url)
                }
                group.leave()
            }
        }
        let model = self.model
        group.notify(queue: .main) {
            model.add(collector.urls)
        }
        return true
    }
}

/// Thread-safe list for URLs arriving from drag-and-drop callbacks.
final class URLCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [URL] = []

    func append(_ url: URL) {
        lock.lock()
        storage.append(url)
        lock.unlock()
    }

    var urls: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

struct JobRow: View {
    @ObservedObject var job: ConversionJob

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: iconName)
                    .foregroundColor(iconColor)
                Text(job.plan.name)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                if job.state == .finished {
                    Button("Finder에서 보기") {
                        NSWorkspace.shared.activateFileViewerSelecting([job.plan.outputRoot])
                    }
                }
            }
            ProgressView(value: Double(job.done), total: Double(max(job.total, 1)))
            HStack {
                Text(statusText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Text(sizeText)
                    .monospacedDigit()
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    private var iconName: String {
        switch job.state {
        case .waiting:
            return "clock"
        case .running:
            return "arrow.triangle.2.circlepath"
        case .finished:
            return job.failed > 0 ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
        }
    }

    private var iconColor: Color {
        switch job.state {
        case .waiting:
            return Color.secondary
        case .running:
            return Color.accentColor
        case .finished:
            return job.failed > 0 ? Color.orange : Color.green
        }
    }

    private var statusText: String {
        switch job.state {
        case .waiting:
            return "대기 중 · \(job.total)개"
        case .running:
            return "\(job.done) / \(job.total) · \(job.current)"
        case .finished:
            if job.plan.replacesOriginals {
                if job.failed > 0 {
                    return "완료 · \(job.total)개 중 \(job.failed)개는 바꾸지 못해 그대로 뒀어요"
                }
                return "완료 · \(job.total)개 · 바뀌기 전 원본은 휴지통에 있어요"
            }
            if job.failed > 0 {
                return "완료 · \(job.total)개 중 \(job.failed)개는 변환하지 못해 원본을 복사했어요"
            }
            return "완료 · \(job.total)개"
        }
    }

    private var sizeText: String {
        guard job.inputBytes > 0 else { return "" }
        let before = ByteCountFormatter.string(fromByteCount: job.inputBytes, countStyle: .file)
        let after = ByteCountFormatter.string(fromByteCount: job.outputBytes, countStyle: .file)
        return "\(before) → \(after)"
    }
}
