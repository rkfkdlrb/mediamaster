import Foundation

enum Capture {
    case stdout
    case stderr
}

/// Runs a tool and returns its exit status and one captured output stream.
/// Only one stream is piped, so a full pipe can never block the tool.
func runTool(_ executable: URL, _ arguments: [String], capture: Capture) -> (status: Int32, output: Data) {
    let process = Process()
    process.executableURL = executable
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    let pipe = Pipe()
    switch capture {
    case .stdout:
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
    case .stderr:
        process.standardOutput = FileHandle.nullDevice
        process.standardError = pipe
    }
    do {
        try process.run()
    } catch {
        return (-1, Data(String(describing: error).utf8))
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, data)
}

/// Finds an executable: a path (absolute or relative) or a name looked up in PATH.
public func findExecutable(_ name: String) -> URL? {
    let fm = FileManager.default
    if name.contains("/") {
        return fm.isExecutableFile(atPath: name) ? URL(fileURLWithPath: name) : nil
    }
    let searchPath = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
    for directory in searchPath.split(separator: ":") {
        let candidate = URL(fileURLWithPath: String(directory)).appendingPathComponent(name)
        if fm.isExecutableFile(atPath: candidate.path) {
            return candidate
        }
    }
    return nil
}
