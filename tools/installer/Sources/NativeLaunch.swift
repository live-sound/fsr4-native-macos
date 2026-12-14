import Foundation
import Darwin

enum NativeMode: String, Sendable, CaseIterable {
    case full, fullRG, lite, liteRG, system, v3 = "V3", v4 = "V4", bbr = "BBR"

    var name: String {
        switch self {
        case .full: "FSR 4 Full"
        case .fullRG: "FSR 4 Full RG"
        case .lite: "FSR 4 Lite"
        case .liteRG: "FSR 4 Lite RG"
        case .system: "MetalFX"
        case .v3, .v4, .bbr: "MetalFX " + rawValue
        }
    }

    // Apple M5, 1280x720 → 1920x1080, patterned motion. See NATIVE_RUNTIME.md.
    var milliseconds: Double? {
        switch self {
        case .full: 2.724
        case .fullRG: 2.060
        case .lite: 1.702
        case .liteRG: 1.842
        case .v3: 0.659
        case .v4: 0.663
        case .bbr: 2.712
        case .system: nil
        }
    }

    enum Tier: Sendable { case low, medium, high }

    // Group the three clusters of reference timings. Quality is a qualitative guide.
    var performance: Tier? {
        guard let milliseconds else { return nil }
        if milliseconds < 1 { return .high }
        if milliseconds < 2.5 { return .medium }
        return .low
    }

    var quality: Tier? {
        switch self {
        case .v3, .v4: .low
        case .bbr, .lite, .liteRG, .fullRG: .medium
        case .full: .high
        case .system: nil
        }
    }

    static func file(in support: URL) -> URL {
        support.appendingPathComponent("fsr4-native-macos/override-mode")
    }

    static func saved(in support: URL = .applicationSupportDirectory) -> NativeMode {
        guard let value = try? String(contentsOf: file(in: support), encoding: .utf8) else { return .full }
        return NativeMode(rawValue: value) ?? .full
    }

    // Atomic replacement of override-mode would strand an inherited descriptor on
    // the old inode. Keep a fixed-width mirror only for sandboxed native launches.
    static func sandboxFile(in support: URL) -> URL {
        file(in: support).deletingLastPathComponent().appendingPathComponent("sandbox-mode-v1")
    }

    static func publishSandboxMode(in support: URL) throws {
        let fd = open(Self.sandboxFile(in: support).path, O_WRONLY | O_CREAT | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw CocoaError(.fileWriteUnknown) }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(),
              info.st_nlink == 1, flock(fd, LOCK_EX) == 0 else { throw CocoaError(.fileWriteUnknown) }
        // Another launch or picker change may have raced us. Always mirror the latest choice.
        let bytes = saved(in: support).rawValue.utf8CString
        guard bytes.count <= 8 else { throw CocoaError(.fileWriteUnknown) }
        let padded = Array(bytes) + [CChar](repeating: 0, count: 8 - bytes.count)
        guard pwrite(fd, padded, padded.count, 0) == padded.count else { throw CocoaError(.fileWriteUnknown) }
    }

    var profile: String? {
        switch self {
        case .full: "exact-fast"
        case .lite: "int8-lite"
        case .fullRG: "lossy2"
        case .liteRG: "int8-lite-lossy"
        default: nil
        }
    }
    var version: String { self == .lite || self == .liteRG ? "4.1.2" : "4.1.1" }
}

// Both launch paths use the same per-process settings. Keep the client's
// existing libraries (notably the Steam overlay) and game-specific variables.
struct NativeLaunch: Sendable {
    let contents: URL
    let mode: NativeMode
    var root: URL { contents.appendingPathComponent("Resources/NativeRuntime") }
    var hook: URL { root.appendingPathComponent("libfsr4hook.dylib") }
    var helper: URL { contents.appendingPathComponent("Helpers/FSR4Steam") }
    private var resolvedHook: String? {
        let path = hook.resolvingSymlinksInPath().path
        guard path.hasPrefix(contents.resolvingSymlinksInPath().path + "/"),
              !path.contains(":"), FileManager.default.isReadableFile(atPath: path) else { return nil }
        return path
    }
    var ready: Bool {
        resolvedHook != nil &&
        FileManager.default.fileExists(atPath: root.appendingPathComponent("build/runtime-msl-v1").path)
    }
    var steamOptions: String { "\"\(helper.path)\" global %command%" }

    func environment(_ inherited: [String: String], steamID: String? = nil) -> [String: String] {
        var env = inherited.filter { !$0.key.hasPrefix("FSR4_") }
        if let steamID {
            env["SteamAppId"] = steamID
            env["SteamGameId"] = steamID
        }
        guard let path = resolvedHook else { return env }
        let libraries = (env["DYLD_INSERT_LIBRARIES"] ?? "").split(separator: ":").map(String.init)
        env["DYLD_INSERT_LIBRARIES"] = ([path] + libraries.filter { $0 != path && $0 != hook.path }).joined(separator: ":")
        env["FSR4_ROOT"] = root.path
        env["FSR4_GLOBAL_MODE"] = mode.rawValue
        if mode.profile != nil { env["FSR4_VERSION"] = mode.version }
        env["FSR4_PROFILE"] = mode.profile
        env["FSR4_REPLACE"] = "1"
        env["FSR4_COMPILE"] = "0"
        env["FSR4_PANEL"] = "0"
        env["FSR4_SETTINGS"] = "none"
        env["FSR4_RCAS"] = "0"
        return env
    }
}
