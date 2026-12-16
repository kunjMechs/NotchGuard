import Foundation

public struct ShellResult: Sendable {
    public var status: Int32
    public var stdout: String
    public init(status: Int32, stdout: String) { self.status = status; self.stdout = stdout }
}

/// Runs a program with an argument array. Never through a shell: service names contain spaces.
public protocol Shell: Sendable {
    func run(_ executable: String, _ args: [String]) throws -> ShellResult
}

public struct ProcessShell: Shell {
    public init() {}
    public func run(_ executable: String, _ args: [String]) throws -> ShellResult {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: executable)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return ShellResult(status: p.terminationStatus, stdout: String(decoding: data, as: UTF8.self))
    }
}
