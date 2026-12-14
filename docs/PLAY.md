# Set up a game in FSR4Mac

[Download the DMG or Mac ZIP](https://github.com/pikandchute/fsr4-native-macos/releases/tag/crossover-v4.8.1).
Move **FSR4Mac** to **Applications**, open it and choose **FSR 4 Full** or
**FSR 4 Lite**.

FSR4Mac isn’t notarized. If macOS says Apple can’t verify the app on
first launch, proceed only if you trust the download and are sure it hasn’t
been altered. Open **System Settings → Privacy & Security**.
Scroll down to FSR4Mac, click **Open Anyway**, then confirm with **Open**.
[Apple’s instructions](https://support.apple.com/en-us/102445)

Find your game or CrossOver bottle in the list. If it’s missing, check **All**,
then use **Add** to select a Mac game, a folder of Mac games, or a CrossOver
bottle folder containing `cxbottle.conf`.

## Steam games

1. For the Mac version, click **Setup** next to the game in FSR4Mac, then
   **Copy Launch Option**. If you play the Windows version, follow the **NotProton** or
   **CrossOver** steps below instead.
2. In Steam, right-click the game and open **Properties → General**. Save any
   existing launch options, then paste the command into **Launch Options**.
3. Click **Play** in Steam and select **MetalFX Temporal** in the game.

## Native games (App Store, recomps, etc.)

1. Click **Launch** in FSR4Mac each time you play.
2. Select **MetalFX Temporal** in the game's graphics settings.

If **Hardened Runtime** or **Library Validation** blocks launch, click **Setup**
to see what the game requires.

## NotProton

1. Use [NotProton 1.3 or later](https://github.com/NotProtonNot/NotProton/releases).
   In FSR4Mac, click **Setup** next to the game and install or update the plugin if prompted.
2. In Steam, open the game's **Properties → Compatibility**. Scroll **all the way
   to the bottom** and turn on **FSR 4** under **FSR4Mac**.
3. Launch from Steam and select **DLSS Super Resolution** in the game.

## CrossOver

Use CrossOver 24 or later with **D3DMetal**. These steps also apply to Steam games
installed inside the bottle.

1. Close all games and bottles using that copy of CrossOver.
2. In FSR4Mac, click **Install** next to the bottle.
3. Launch the game through CrossOver and select **DLSS Super Resolution**.

On CrossOver 26, installation changes the shared D3DMetal framework. To restore
it, click **Remove…** for each configured bottle.
