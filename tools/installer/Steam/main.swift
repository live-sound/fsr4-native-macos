import Foundation
import Darwin

// Steam expands %command% to its original target and arguments. Replace
// this process so Steam can track the game PID and exit status.
func fail(_ reason: String) -> Never {
    FileHandle.standardError.write(Data(("FSR4Steam: " + reason + "\n").utf8))
    exit(1)
}

let args = CommandLine.arguments
// Also accept launch options copied before the global picker.
guard args.count >= 3, ["global", "full", "lite", "--direct"].contains(args[1]),
      let tool = Bundle.main.executableURL else { fail("expected global followed by %command%") }
let launch = NativeLaunch(contents: tool.resolvingSymlinksInPath().deletingLastPathComponent().deletingLastPathComponent(), mode: .saved())
guard launch.ready else { fail("Missing native runtime") }
let target = URL(fileURLWithPath: args[2]).resolvingSymlinksInPath()
let app = target.pathExtension == "app" ? target : target.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
guard app.pathExtension == "app", let bundle = Bundle(url: app), let executable = bundle.executableURL,
      target == app || executable.resolvingSymlinksInPath() == target,
      bundle.executableArchitectures?.contains(NSNumber(value: NSBundleExecutableArchitectureARM64)) == true
else { fail("Steam must supply a native arm64 game .app or its main executable") }

let inherited = ProcessInfo.processInfo.environment
// An existing Steam option can survive an update to a restricted build.
// Preserve normal Steam play without requesting the hook in that case.
let policy = GameSigning.inspectLaunch(executable)
let blocked = policy.signing.unsupported
if blocked {
    FileHandle.standardError.write(Data("FSR 4 unsupported by game signing policy. Starting normally.\n".utf8))
}
var env = blocked ? inherited : launch.environment(inherited)
if !blocked && args[1] != "--direct" { env["FSR4_STEAM_NATIVE"] = "1" }

// execv preserves our PID and these two open files. The game never needs
// access to the manager's directories or the user's home outside its sandbox.
if !blocked && policy.sandboxed {
    let support = URL.applicationSupportDirectory
    let cache = URL.cachesDirectory.appendingPathComponent("fsr4-native-macos/activity-v1")
    do {
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: NativeMode.file(in: support).deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try NativeMode.publishSandboxMode(in: support)
        let mode = open(NativeMode.sandboxFile(in: support).path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard mode >= 0 else { throw CocoaError(.fileReadUnknown) }
        let file = cache.appendingPathComponent("\(getpid())-\(UUID().uuidString).live")
        let activity = open(file.path, O_RDWR | O_CREAT | O_EXCL | O_EXLOCK | O_NONBLOCK, 0o600)
        guard activity >= 0 else { close(mode); throw CocoaError(.fileWriteUnknown) }
        env["FSR4_ACTIVITY_FD"] = String(activity)
        env["FSR4_MODE_FD"] = String(mode)
    } catch {
        FileHandle.standardError.write(Data("FSR4Mac: sandbox activity unavailable: \(error)\n".utf8))
    }
}
for key in inherited.keys where !blocked && key.hasPrefix("FSR4_") { unsetenv(key) }
for (key, value) in env where inherited[key] != value { setenv(key, value, 1) }
var argv = ([executable.path] + args.dropFirst(3)).map { strdup($0) }
argv.append(nil)
execv(executable.path, &argv)
fail(String(cString: strerror(errno)))
