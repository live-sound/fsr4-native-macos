import Foundation

@main struct SandboxTest {
    @MainActor static func main() throws {
        let app = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("Contents")
        let support = URL.applicationSupportDirectory
        let home = URL(fileURLWithPath: CommandLine.arguments[2]).resolvingSymlinksInPath().path
        precondition(URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path == home &&
                     support.path.hasPrefix(home + "/"), "Home mismatch: \(NSHomeDirectory()) \(support.path) vs \(home)")
        let provider = MFXSwitch(support: support, runtime: app.appendingPathComponent("Resources/MFXSwitch"))
        precondition(HookActivity.directory.path.hasPrefix(home + "/"))
        let exe = URL(fileURLWithPath: CommandLine.arguments[3])
        let launch = NativeLaunch(contents: app, mode: .system)
        let modes: [NativeMode] = [.system, .full, .system, .lite, .system]
        for route in ["direct", "steam", "dlopen"] {
            try provider.setMode(.system)
            let task = Process()
            task.executableURL = exe
            if route == "steam" {
                task.executableURL = launch.helper
                task.arguments = ["global", exe.path]
                task.environment = ProcessInfo.processInfo.environment.merging(["SteamAppId": "123"]) { _, v in v }
            } else if route == "direct" {
                task.environment = launch.environment(ProcessInfo.processInfo.environment)
            } else {
                task.arguments = [launch.hook.resolvingSymlinksInPath().path]
            }
            let input = Pipe(), output = Pipe()
            task.standardInput = input
            task.standardOutput = output
            // Ignore other live games during the real discovery query.
            func listen(_ scanner: GameActivityScanner) -> SandboxDiscovery {
                SandboxDiscovery(scanner: scanner) { task.isRunning && $0 == task.processIdentifier }
            }
            var scanner = GameActivityScanner()
            var discovery: SandboxDiscovery?
            if route != "dlopen" { discovery = listen(scanner) }
            try task.run()
            let pid = task.processIdentifier
            func expect(_ text: String) {
                let line = output.fileHandleForReading.readData(ofLength: text.utf8.count)
                precondition(line == Data(text.utf8), "\(route) expected \(text)")
            }
            func snapshot(_ scanner: GameActivityScanner) -> HookActivity? {
                var hosts: [HookActivity]?
                Task { @MainActor in hosts = await scanner.snapshot(installations: [:]) }
                repeat { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.025)) } while hosts == nil
                return hosts?.first { $0.id == pid }
            }
            func waitForHost(_ scanner: GameActivityScanner) -> HookActivity {
                for _ in 0..<100 {
                    if let host = snapshot(scanner) { return host }
                }
                fatalError("\(route) did not discover \(pid)")
            }
            expect("ready\n")
            if discovery == nil { discovery = listen(scanner) }
            let host = waitForHost(scanner)
            precondition(host.indicator == .loaded && host.steamID == (route == "steam" ? 123 : 0))
            for (index, mode) in modes.enumerated() {
                if index == 3 {
                    // Reconnect with no in-memory history while the game blocks in getchar.
                    discovery = nil
                    scanner = GameActivityScanner()
                    discovery = listen(scanner)
                    precondition(waitForHost(scanner).session == host.session)
                }
                try provider.setMode(mode)
                try input.fileHandleForWriting.write(contentsOf: Data([10]))
                expect("frame\n")
                let active = waitForHost(scanner)
                precondition(active.metrics?.contains("1280×720 → 1920×1080") == true && !active.fallback)
            }
            try input.fileHandleForWriting.write(contentsOf: Data([10]))
            task.waitUntilExit()
            precondition(task.terminationStatus == 0 && snapshot(scanner) == nil)
            withExtendedLifetime(discovery) {}
            print("Sandbox \(route) passed: discovery, activity, restart, Full/Lite switching and exit")
        }
    }
}
