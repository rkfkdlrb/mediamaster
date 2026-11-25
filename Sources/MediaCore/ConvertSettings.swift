import Foundation

/// Conversion targets. Images keep their aspect ratio and are shrunk to fit inside the box;
/// nothing is ever enlarged, and files that already fit are copied unchanged.
public struct ConvertSettings: Codable, Equatable, Sendable {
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
    /// Shorter side of videos (240 = 240p). Portrait videos are limited by width.
    public var videoShortSide: Int = 240
    public var videoFPS: Int = 30
    /// x264 CRF: lower = better quality, bigger file.
    public var videoCRF: Int = 26

    public init() {}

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
