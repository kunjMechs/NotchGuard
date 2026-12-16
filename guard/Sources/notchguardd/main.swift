import Foundation
import GuardCore

// Root LaunchDaemon. One run per launch (launchd: RunAtLoad + StartInterval 60 + WatchPaths).
let paths = GuardPaths(root: URL(fileURLWithPath: "/"))
let label = "com.kunj.notchguard"

func fetchList() throws -> String {
    var req = URLRequest(url: Blocklist.sourceURL)
    req.timeoutInterval = 30
    var result: Result<String, Error> = .failure(EngineError.listFetchFailed)
    let done = DispatchSemaphore(value: 0)
    URLSession.shared.dataTask(with: req) { data, resp, err in
        if let data, (resp as? HTTPURLResponse)?.statusCode == 200 {
            result = .success(String(decoding: data, as: UTF8.self))
        } else if let err { result = .failure(err) }
        done.signal()
    }.resume()
    done.wait()
    return try result.get()
}

func uninstallSelf() {
    let fm = FileManager.default
    for p in ["/usr/local/bin/notchguardctl", "/Library/LaunchDaemons/\(label).plist", paths.support.path] {
        try? fm.removeItem(atPath: p)
    }
    _ = try? ProcessShell().run("/bin/launchctl", ["bootout", "system/\(label)"])
}

let engine = Engine(paths: paths, shell: ProcessShell(), monotonic: SystemMonotonic(),
                    systemTimes: .current(), fetchList: fetchList)
do {
    if CommandLine.arguments.contains("--install") {
        try engine.install(now: Date())
    } else if try engine.runOnce(now: Date()) == .uninstall {
        uninstallSelf()
    }
} catch {
    FileHandle.standardError.write(Data("[notchguardd] \(Date()) error: \(error)\n".utf8))
    exit(1)
}
