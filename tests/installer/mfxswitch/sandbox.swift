import Foundation

@main struct SandboxTest {
    static func main() throws {
        let app = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("Contents")
        let support = URL.applicationSupportDirectory
        let home = URL(fileURLWithPath: CommandLine.arguments[2]).resolvingSymlinksInPath().path
        precondition(URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path == home &&
                     support.path.hasPrefix(home + "/"), "Home mismatch: \(NSHomeDirectory()) \(support.path) vs \(home)")
        let provider = MFXSwitch(support: support, runtime: app.appendingPathComponent("Resources/MFXSwitch"))
        precondition(HookActivity.directory.path.hasPrefix(home + "/"))
        for (route, race) in [("--direct", false), ("global", false), ("--direct", true)] {
            try provider.setMode(.system)
            let task = Process()
            task.executableURL = app.appendingPathComponent("Helpers/FSR4Steam")
            task.arguments = [route, CommandLine.arguments[3]]
            var env = ProcessInfo.processInfo.environment
            env["SteamAppId"] = "123"
            if race { env["TEST_PICKER_RACE"] = "1" }
            task.environment = env
            let input = Pipe(), output = Pipe()
            task.standardInput = input
            task.standardOutput = output
            try task.run()
            let pid = task.processIdentifier
            // A picker change immediately after spawn must survive helper startup.
            if race { try provider.setMode(.full) }
            for next in race ? [NativeMode.system, .system] : [.full, .system, .system] {
                let line = output.fileHandleForReading.readData(ofLength: 6)
                precondition(line == Data("frame\n".utf8), "missing sandbox frame")
                let host = HookActivity.snapshot().first { $0.id == pid }
                precondition(host?.metrics?.contains("1280×720 → 1920×1080") == true, "missing activity")
                precondition(host?.fallback == false)
                precondition(host?.steamID == (route == "global" ? 123 : 0))
                try provider.setMode(next)
                try input.fileHandleForWriting.write(contentsOf: Data([10]))
            }
            task.waitUntilExit()
            precondition(task.terminationStatus == 0)
            precondition(!HookActivity.snapshot().contains { $0.id == pid })
            print("Sandbox \(route) passed, picker during launch: \(race)")
        }
    }
}
