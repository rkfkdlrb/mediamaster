import Foundation

/// What ffprobe reports about the first video (or image) stream of a file.
public struct MediaInfo: Sendable {
    public let codec: String
    public let width: Int
    public let height: Int
    public let pixelFormat: String
    public let fps: Double
}

private struct ProbeOutput: Decodable {
    let streams: [ProbeStream]?
}

private struct ProbeStream: Decodable {
    let codec_name: String?
    let width: Int?
    let height: Int?
    let pix_fmt: String?
    let avg_frame_rate: String?
}

func probe(_ file: URL, ffprobe: URL) -> MediaInfo? {
    let arguments = [
        "-v", "error",
        "-select_streams", "v:0",
        "-show_entries", "stream=codec_name,width,height,pix_fmt,avg_frame_rate",
        "-of", "json",
        "file:" + file.path,
    ]
    let result = runTool(ffprobe, arguments, capture: .stdout)
    guard result.status == 0,
          let parsed = try? JSONDecoder().decode(ProbeOutput.self, from: result.output),
          let stream = parsed.streams?.first,
          let width = stream.width,
          let height = stream.height,
          width > 0, height > 0
    else {
        return nil
    }
    return MediaInfo(
        codec: stream.codec_name ?? "",
        width: width,
        height: height,
        pixelFormat: stream.pix_fmt ?? "",
        fps: parseRate(stream.avg_frame_rate ?? "0/0")
    )
}

/// "30000/1001" -> 29.97, "0/0" -> 0
func parseRate(_ text: String) -> Double {
    let parts = text.split(separator: "/")
    if parts.count == 2, let numerator = Double(parts[0]), let denominator = Double(parts[1]), denominator > 0 {
        return numerator / denominator
    }
    return Double(text) ?? 0
}
