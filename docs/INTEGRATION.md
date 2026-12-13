# Integrate FSR 4 into a launcher or game

[MFXSwitch](MFXSWITCH.md) lets games and launchers use the player’s chosen MetalFX provider.
On macOS, a separately installed provider lets developers support models whose weights they
can’t redistribute. FSR4Mac registers as a provider when opened.

| What you build | What to do |
| --- | --- |
| Mac launcher or compatibility tool | Pass the library path to the game at launch. |
| Mac game, recomp or emulator | Load the library before the renderer creates its first MetalFX object. |
| iOS IPA builder | Link the provider at build time and submit frames from the renderer. |

On macOS, [find the default provider](MFXSWITCH.md#discovery-on-macos) at each launch and
resolve `default/lib/libMFXSwitch.dylib` to an absolute path. Apply the
[library trust guidance](MFXSWITCH.md#dylib-trust) to that path. If no provider is available
or the player opts out, start the game normally.

## Mac launchers

Set `DYLD_INSERT_LIBRARIES` on the process that will create the MetalFX scaler. If a launcher
or compatibility tool starts several processes, pass the resolved library path to the one that
renders the game. Preserve existing entries such as the Steam overlay. In this example, pass
`nil` to launch without the provider.

```swift
import Foundation

func launch(_ game: Process, resolvedLibrary: URL?) throws {
    if let path = resolvedLibrary?.path, !path.contains(":") {
        var env = game.environment ?? ProcessInfo.processInfo.environment
        let key = "DYLD_INSERT_LIBRARIES"
        let existing = (env[key] ?? "").split(separator: ":").map(String.init)
        env[key] = ([path] + existing.filter { $0 != path }).joined(separator: ":")
        game.environment = env
    }
    try game.run()
}
```

## Mac renderers

For a game, recomp or emulator that controls its own renderer, load the resolved library once
in the rendering process. Do this before creating the first MetalFX object and keep the
library loaded until the process exits.

```swift
import Darwin
import Foundation

func loadProvider(_ resolvedLibrary: URL) -> UnsafeMutableRawPointer? {
    dlopen(resolvedLibrary.path, RTLD_NOW | RTLD_LOCAL | RTLD_FIRST)
}
```

Continue using **MetalFX Temporal** with the same inputs and reset signals. FSR4Mac intercepts
those calls. If `dlopen` returns `nil`, the same code uses system MetalFX. A renderer that
only supplies a final image needs to add temporal inputs such as depth and motion vectors
first.

Most Mac games can follow the model selected in FSR4Mac. For an optional in-game picker, use
the library handle to
[check the optional C API](MFXSWITCH.md#optional-macos-upscaler-model-selection) and keep
**Follow provider** as the default.

**Verify either Mac integration.** Select FSR 4 Full or Lite and enable temporal upscaling in
the game. In the rendering process’s log, `loaded pid=` confirms the library loaded. Look for
`4.1.1 encoded owner=` (Full) or `4.1.2 encoded owner=` (Lite) to confirm it processed a
frame.

## iOS IPA builders

1. **Choose the provider when building the IPA.** Check the
   [iOS manifest fields](MFXSWITCH.md#ios-manifest-fields). If the default has no iOS SDK,
   offer another registered provider. Changing the Mac default later won’t change an installed
   IPA.
2. **Bundle the provider library.** Link `iOS/lib/libMFXSwitch.a` and include
   `iOS/include/mfxswitch.h`. Copy `iOS/Resources/` into the app bundle, preserving its
   contents and directory structure. For FSR4Mac, link Foundation, Metal, libc++ and zlib. See
   the [build instructions](NATIVE_RUNTIME.md#ios-static-library).
3. **Check the API at startup.** Verify that the
   [frame submission callbacks](MFXSWITCH.md#api-compatibility) are available. If any are
   missing, use system MetalFX.
4. **Add an in-game model picker.** iOS has no system-wide MFXSwitch model selector. When the
   [model selection callbacks](MFXSWITCH.md#model-selection-on-ios) are available,
   [list the provider’s upscalers](NATIVE_RUNTIME.md#querying-upscaler-models) and save the
   player’s choice. Before rendering, call `selectUpscalerModel` with the absolute path to the
   bundled copy of `iOS/Resources/` and the selected model ID.
5. **Submit each frame.** Fill in `MFXSwitchFrameV1` and call `api->encode`. If the provider
   declines the frame, invalidate its history and submit the original inputs to system
   MetalFX. See [frame submission and cleanup](MFXSWITCH.md#submitting-frames-on-ios).

**Verify on iOS.** On the device, confirm that `encode` returns `1` during gameplay. Test the
system MetalFX path separately with the provider disabled.
