import Foundation

/// Conversion targets. Images keep their aspect ratio and are shrunk to fit inside the box;
/// nothing is ever enlarged, and files that already fit are left alone.
public struct ConvertSettings: Codable, Equatable, Sendable {
    /// true: shrink the dropped files themselves (replaced originals go to the Trash).
    /// false: write a "_compact" copy next to them and keep the originals.
    public var replaceOriginals: Bool = true
    /// Covers, back covers, 3D boxes, physical media and marquees: longest side.
    public var coverMax: Int = 720
    /// Screenshots, title screens and miximages.
    public var screenWidth: Int = 960
    public var screenHeight: Int = 540
    /// Fanart (full-screen backgrounds).
    public var backgroundWidth: Int = 1920
    public var backgroundHeight: Int = 1080
    /// ffmpeg -q:v for JPG output: 2 (best) ... 31 (worst).
    public var jpegQuality: Int = 3
    /// Shorter side of videos (360 = 360p). Portrait videos are limited by width.
    public var videoShortSide: Int = 360
    public var videoFPS: Int = 30
    /// x264 CRF: lower = better quality, bigger file.
    public var videoCRF: Int = 26

    public init() {}

    enum CodingKeys: String, CodingKey {
        case replaceOriginals
        case coverMax
        case screenWidth
        case screenHeight
        case backgroundWidth
        case backgroundHeight
        case jpegQuality
        case videoShortSide
        case videoFPS
        case videoCRF
    }

    /// Reads saved settings. Keys missing from older versions keep their defaults.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try container.decodeIfPresent(Bool.self, forKey: .replaceOriginals) { replaceOriginals = value }
        if let value = try container.decodeIfPresent(Int.self, forKey: .coverMax) { coverMax = value }
        if let value = try container.decodeIfPresent(Int.self, forKey: .screenWidth) { screenWidth = value }
        if let value = try container.decodeIfPresent(Int.self, forKey: .screenHeight) { screenHeight = value }
        if let value = try container.decodeIfPresent(Int.self, forKey: .backgroundWidth) { backgroundWidth = value }
        if let value = try container.decodeIfPresent(Int.self, forKey: .backgroundHeight) { backgroundHeight = value }
        if let value = try container.decodeIfPresent(Int.self, forKey: .jpegQuality) { jpegQuality = value }
        if let value = try container.decodeIfPresent(Int.self, forKey: .videoShortSide) { videoShortSide = value }
        if let value = try container.decodeIfPresent(Int.self, forKey: .videoFPS) { videoFPS = value }
        if let value = try container.decodeIfPresent(Int.self, forKey: .videoCRF) { videoCRF = value }
    }

    /// The same settings with every value clamped to a sane range.
    public var sanitized: ConvertSettings {
        var s = self
        s.coverMax = ConvertSettings.clamp(s.coverMax, 64, 8192)
        s.screenWidth = ConvertSettings.clamp(s.screenWidth, 64, 8192)
        s.screenHeight = ConvertSettings.clamp(s.screenHeight, 64, 8192)
        s.backgroundWidth = ConvertSettings.clamp(s.backgroundWidth, 64, 8192)
        s.backgroundHeight = ConvertSettings.clamp(s.backgroundHeight, 64, 8192)
        s.jpegQuality = ConvertSettings.clamp(s.jpegQuality, 2, 31)
        s.videoShortSide = ConvertSettings.clamp(s.videoShortSide, 64, 4320) / 2 * 2
        s.videoFPS = ConvertSettings.clamp(s.videoFPS, 1, 240)
        s.videoCRF = ConvertSettings.clamp(s.videoCRF, 0, 51)
        return s
    }

    static func clamp(_ value: Int, _ low: Int, _ high: Int) -> Int {
        return min(max(value, low), high)
    }
}
