import AppKit
import Foundation

let bundleID = "com.typewhisper.mac"
let cli = URL(fileURLWithPath: "/Library/Application Support/org.pqrs/Karabiner-Elements/bin/karabiner_cli")
let leaseMilliseconds: Int64 = 12_000
let refreshInterval: TimeInterval = 4

func publishState() {
    let running = !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    let now = Int64(Date().timeIntervalSince1970 * 1000)
    let expiry = running ? now + leaseMilliseconds : 0
    let process = Process()
    process.executableURL = cli
    process.arguments = ["--set-variables", "{\"typewhisper_skill_active_until\":\(expiry)}"]
    do {
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            FileHandle.standardError.write(Data("Karabiner CLI 更新状态失败。\n".utf8))
        }
    } catch {
        FileHandle.standardError.write(Data("无法运行 Karabiner CLI。\n".utf8))
    }
}

guard FileManager.default.isExecutableFile(atPath: cli.path) else {
    FileHandle.standardError.write(Data("请先安装 Karabiner-Elements。\n".utf8))
    exit(1)
}

let notifications = NSWorkspace.shared.notificationCenter
let launchObserver = notifications.addObserver(forName: NSWorkspace.didLaunchApplicationNotification,
                                               object: nil, queue: .main) { _ in publishState() }
let quitObserver = notifications.addObserver(forName: NSWorkspace.didTerminateApplicationNotification,
                                             object: nil, queue: .main) { _ in publishState() }
let heartbeat = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { _ in
    publishState()
}
publishState()
RunLoop.main.run()
